"""Local proxy tunnels, Xray process management and browser launching.

The active tunnel is loopback-only.  Frontends can manage the per-user system
proxy through an HTTP bridge; browser launch uses a clean system-proxy profile.
Connectivity tests never change system proxy settings.
"""

from __future__ import annotations

import base64
import hashlib
import os
import platform
import select
import shutil
import socket
import socketserver
import ssl
import struct
import subprocess
import threading
import time
import uuid
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Dict, List, Optional, Tuple
from urllib.parse import unquote, urlsplit
from urllib.request import Request, urlopen

from .models import Server, Settings, TestResult
from .traffic import TrafficMonitor

XRAY_VERSION = "26.11.9"
XRAY_ASSETS: Dict[str, str] = {
    "windows-64": "1262522266337b824f07beb8e1375786b437683b3890105469088f8e17e0a69d",
    "windows-32": "a5b6d456688612b678d2d528626d192972c96e645ae4e1e7fbb2566421f60bce",
    "windows-arm64-v8a": "9fdd48ff890e54ffdc37f92df9037c940fe4d4f914755b70cc644b97e9678a83",
    "win7-64": "df87ef380c58d3e2286b4e49834f4b6a4819a8155ebf9124b4610b0d8148af7e",
    "win7-32": "48a8b160a0f45d21bd56aa81d74c2420758fa72abac75b4b6faf45767c5ef48f",
}


class EngineError(RuntimeError):
    pass


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return int(sock.getsockname()[1])


def _recv_exact(sock: socket.socket, length: int) -> bytes:
    data = bytearray()
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
    return bytes(data)


def _recv_until(sock: socket.socket, marker: bytes, limit: int = 65536) -> bytes:
    data = bytearray()
    while marker not in data:
        chunk = sock.recv(4096)
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
        if len(data) > limit:
            raise EngineError("Proxy response headers are too large")
    return bytes(data)


def _encode_address(host: str) -> bytes:
    host = host.strip("[]")
    try:
        address = __import__("ipaddress").ip_address(host)
    except ValueError:
        encoded = host.encode("idna")
        if not 1 <= len(encoded) <= 255:
            raise EngineError("Invalid destination host")
        return b"\x03" + bytes([len(encoded)]) + encoded
    if address.version == 4:
        return b"\x01" + address.packed
    return b"\x04" + address.packed


def _read_socks_address(sock: socket.socket, atyp: int) -> str:
    if atyp == 1:
        return socket.inet_ntoa(_recv_exact(sock, 4))
    if atyp == 4:
        return socket.inet_ntop(socket.AF_INET6, _recv_exact(sock, 16))
    if atyp == 3:
        length = _recv_exact(sock, 1)[0]
        return _recv_exact(sock, length).decode("idna", "replace")
    raise EngineError("Unsupported SOCKS address type")


def _read_socks_reply(sock: socket.socket) -> None:
    header = _recv_exact(sock, 4)
    if header[0] != 5 or header[1] != 0:
        raise EngineError("The upstream SOCKS5 proxy rejected the connection")
    _read_socks_address(sock, header[3])
    _recv_exact(sock, 2)


def _relay(
    client: socket.socket,
    upstream: socket.socket,
    on_bytes: Optional[Callable[[int, int], None]] = None,
) -> None:
    client.settimeout(1)
    upstream.settimeout(1)
    while True:
        readable, _, _ = select.select([client, upstream], [], [], 1)
        if not readable:
            continue
        for source in readable:
            destination = upstream if source is client else client
            try:
                data = source.recv(65536)
            except (OSError, socket.timeout):
                continue
            if not data:
                return
            destination.sendall(data)
            if on_bytes is not None:
                # Count only bytes successfully written to the destination.
                # Monitoring must never be allowed to break the relay.
                try:
                    if source is client:
                        on_bytes(len(data), 0)
                    else:
                        on_bytes(0, len(data))
                except Exception:
                    pass


class _ClassicHandler(socketserver.BaseRequestHandler):
    def handle(self) -> None:
        client = self.request
        upstream: Optional[socket.socket] = None
        monitor = getattr(self.server, "traffic_monitor", None)
        event_id: Optional[str] = None
        event_status = "error"
        try:
            client.settimeout(15)
            version, count = _recv_exact(client, 2)
            if version != 5:
                return
            methods = _recv_exact(client, count)
            # No authentication is required on the loopback listener.  The
            # upstream credentials, if any, are handled below.
            client.sendall(b"\x05\x00")
            version, command, _reserved, atyp = _recv_exact(client, 4)
            if version != 5 or command != 1:
                client.sendall(b"\x05\x07\x00\x01\x00\x00\x00\x00\x00\x00")
                return
            host = _read_socks_address(client, atyp)
            port = struct.unpack("!H", _recv_exact(client, 2))[0]
            if monitor is not None:
                authority = host if ":" not in host else "[" + host + "]"
                try:
                    event_id = monitor.begin("%s:%d" % (authority, port))
                except Exception:
                    event_id = None
            upstream = self.server.connect_upstream(host, port)  # type: ignore[attr-defined]
            if event_id is not None:
                try:
                    monitor.connected(event_id)
                except Exception:
                    pass
            client.sendall(b"\x05\x00\x00\x01\x00\x00\x00\x00\x00\x00")
            if event_id is None:
                _relay(client, upstream)
            else:
                _relay(
                    client,
                    upstream,
                    lambda up, down: monitor.add_bytes(event_id, up, down),  # type: ignore[union-attr]
                )
            event_status = "done"
        except (EngineError, OSError, ValueError):
            try:
                client.sendall(b"\x05\x05\x00\x01\x00\x00\x00\x00\x00\x00")
            except OSError:
                pass
        finally:
            if event_id is not None and monitor is not None:
                try:
                    monitor.finish(event_id, event_status)
                except Exception:
                    pass
            if upstream is not None:
                try:
                    upstream.close()
                except OSError:
                    pass
            try:
                client.close()
            except OSError:
                pass


class _ClassicServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, address: Tuple[str, int], server: Server, traffic: Optional[TrafficMonitor] = None):
        self.proxy_server = server
        self.traffic_monitor = traffic or TrafficMonitor(server.name, "classic")
        super().__init__(address, _ClassicHandler)

    def connect_upstream(self, host: str, port: int) -> socket.socket:
        proxy = self.proxy_server
        parsed = urlsplit(proxy.link or proxy.url)
        username = unquote(parsed.username or "")
        password = unquote(parsed.password or "")
        timeout = 15
        if proxy.kind == "http":
            upstream = socket.create_connection((proxy.address, proxy.port), timeout=timeout)
            upstream.settimeout(timeout)
            authority = host if ":" not in host else "[" + host + "]"
            request = (
                "CONNECT %s:%d HTTP/1.1\r\nHost: %s:%d\r\n"
                % (authority, port, authority, port)
            )
            if username:
                token = base64.b64encode((username + ":" + password).encode()).decode()
                request += "Proxy-Authorization: Basic " + token + "\r\n"
            request += "Proxy-Connection: Keep-Alive\r\n\r\n"
            upstream.sendall(request.encode("ascii"))
            response = _recv_until(upstream, b"\r\n\r\n")
            status = response.split(b"\r\n", 1)[0]
            if b" 200 " not in status and not status.endswith(b" 200"):
                upstream.close()
                raise EngineError("HTTP proxy CONNECT failed: " + status.decode("latin1", "replace"))
            return upstream

        upstream = socket.create_connection((proxy.address, proxy.port), timeout=timeout)
        upstream.settimeout(timeout)
        if username:
            # Username/password authentication is offered only when credentials
            # were explicitly present in the user's own classic proxy URL.
            upstream.sendall(b"\x05\x02\x00\x02")
            methods = _recv_exact(upstream, 2)
            if methods != b"\x05\x02":
                upstream.close()
                raise EngineError("SOCKS5 authentication was rejected")
            user_bytes = username.encode("utf-8")
            pass_bytes = password.encode("utf-8")
            if len(user_bytes) > 255 or len(pass_bytes) > 255:
                upstream.close()
                raise EngineError("SOCKS5 credentials are too long")
            upstream.sendall(
                b"\x01" + bytes([len(user_bytes)]) + user_bytes + bytes([len(pass_bytes)]) + pass_bytes
            )
            auth = _recv_exact(upstream, 2)
            if auth != b"\x01\x00":
                upstream.close()
                raise EngineError("SOCKS5 authentication failed")
        else:
            upstream.sendall(b"\x05\x01\x00")
            if _recv_exact(upstream, 2) != b"\x05\x00":
                upstream.close()
                raise EngineError("SOCKS5 proxy rejected no-auth login")
        upstream.sendall(b"\x05\x01\x00" + _encode_address(host) + struct.pack("!H", port))
        _read_socks_reply(upstream)
        upstream.settimeout(None)
        return upstream


class ClassicTunnel:
    """A loopback SOCKS5 listener which forwards through one classic proxy."""

    def __init__(self, server: Server, traffic: Optional[TrafficMonitor] = None):
        self.server = server
        self.traffic = traffic or TrafficMonitor(server.name, "classic")
        self._httpd: Optional[_ClassicServer] = None
        self._thread: Optional[threading.Thread] = None
        self.port = 0

    def __enter__(self) -> "ClassicTunnel":
        self._httpd = _ClassicServer(("127.0.0.1", 0), self.server, self.traffic)
        self.port = int(self._httpd.server_address[1])
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)
        self._thread.start()
        return self

    def __exit__(self, *_args) -> None:
        self.close()

    def close(self) -> None:
        if self._httpd is not None:
            self._httpd.shutdown()
            self._httpd.server_close()
            self._httpd = None
        if self._thread is not None:
            self._thread.join(timeout=2)
            self._thread = None
        self.traffic.close()

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port


@dataclass
class XrayProcess:
    process: subprocess.Popen
    port: int
    config_path: Path
    log_path: Path
    _log_handle: object
    metrics_port: Optional[int] = None

    def stop(self) -> None:
        try:
            if self.process.poll() is None:
                self.process.terminate()
                try:
                    self.process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    self.process.kill()
                    self.process.wait(timeout=2)
        except OSError:
            pass
        try:
            self._log_handle.close()  # type: ignore[attr-defined]
        except Exception:
            pass


class XrayManager:
    """Find, verify and run the official Xray executable."""

    def __init__(self, work_dir: Path, settings: Settings, log: Optional[Callable[[str], None]] = None):
        self.work_dir = Path(work_dir)
        self.work_dir.mkdir(parents=True, exist_ok=True)
        self.settings = settings
        self.log = log or (lambda _message: None)
        self._exe: Optional[Path] = None
        self._ensure_lock = threading.RLock()

    @staticmethod
    def _version_ok(exe: Path) -> bool:
        try:
            result = subprocess.run(
                [str(exe), "version"],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=10,
                check=False,
            )
            return result.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            return False

    def _candidate(self) -> Optional[Path]:
        if self.settings.xray_path.strip():
            candidate = Path(self.settings.xray_path.strip()).expanduser()
            return candidate if candidate.is_file() else None
        candidates = [self.work_dir / "xray.exe", self.work_dir / "xray" / "xray.exe"]
        candidates.extend(
            Path(location)
            for location in (shutil.which("xray"), shutil.which("xray.exe"))
            if location
        )
        for candidate in candidates:
            if candidate.is_file() and self._version_ok(candidate):
                return candidate
        return None

    def ensure(self) -> Path:
        # Parallel tests may request Xray at the same time; only one download
        # and executable probe should run.
        with self._ensure_lock:
            if self._exe and self._exe.is_file():
                return self._exe
            candidate = self._candidate()
            if candidate is not None and self._version_ok(candidate):
                self._exe = candidate
                return candidate
            if self.settings.xray_path.strip():
                raise EngineError("The configured Xray executable cannot be run: " + self.settings.xray_path)
            if os.name != "nt":
                raise EngineError(
                    "Xray was not found. Install xray or set its path in Settings; "
                    "the automatic downloader currently targets Windows."
                )
            self._exe = self._download()
            return self._exe

    @staticmethod
    def _asset_name() -> str:
        machine = platform.machine().lower()
        if machine in {"arm64", "aarch64"}:
            return "windows-arm64-v8a"
        if machine in {"x86", "i386", "i686"}:
            return "windows-32"
        return "windows-64"

    def _download(self) -> Path:
        asset = self._asset_name()
        expected = XRAY_ASSETS[asset]
        filename = "Xray-%s.zip" % asset
        url = "https://github.com/XTLS/Xray-core/releases/download/v%s/%s" % (XRAY_VERSION, filename)
        directory = self.work_dir / "xray"
        directory.mkdir(parents=True, exist_ok=True)
        archive = directory / filename
        if not archive.is_file() or self._sha256(archive) != expected:
            self.log("Downloading Xray %s (one time, SHA-256 verified)..." % XRAY_VERSION)
            partial = archive.with_suffix(".part")
            try:
                request = Request(url, headers={"User-Agent": "Arena-Proxy-Python"})
                with urlopen(request, timeout=45) as response, partial.open("wb") as output:
                    while True:
                        chunk = response.read(1024 * 256)
                        if not chunk:
                            break
                        output.write(chunk)
                if self._sha256(partial) != expected:
                    raise EngineError("Xray download hash mismatch")
                partial.replace(archive)
            except Exception as exc:
                try:
                    partial.unlink()
                except OSError:
                    pass
                if isinstance(exc, EngineError):
                    raise
                raise EngineError("Could not download Xray: %s" % exc) from exc
        exe = directory / "xray.exe"
        try:
            with zipfile.ZipFile(archive) as zipped:
                names = [name for name in zipped.namelist() if name.replace("\\", "/") == "xray.exe"]
                if len(names) != 1:
                    raise EngineError("The Xray archive does not contain xray.exe")
                with zipped.open(names[0]) as source, exe.open("wb") as output:
                    shutil.copyfileobj(source, output)
        except (zipfile.BadZipFile, OSError) as exc:
            raise EngineError("Could not extract Xray: %s" % exc) from exc
        if not self._version_ok(exe):
            raise EngineError("Downloaded xray.exe did not start; check antivirus or permissions")
        try:
            archive.unlink()
        except OSError:
            pass
        self.log("Xray is ready.")
        return exe

    @staticmethod
    def _sha256(path: Path) -> str:
        digest = hashlib.sha256()
        try:
            with path.open("rb") as handle:
                for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                    digest.update(chunk)
        except OSError:
            return ""
        return digest.hexdigest()

    @staticmethod
    def config_for(
        server: Server,
        port: int,
        metrics_port: Optional[int] = None,
    ) -> Dict[str, object]:
        if not server.outbound:
            raise EngineError("This server has no Xray outbound")
        outbound = dict(server.outbound)
        outbound["tag"] = "out0"
        config: Dict[str, object] = {
            "log": {"loglevel": "warning", "access": "none"},
            "inbounds": [
                {
                    "tag": "in0",
                    "listen": "127.0.0.1",
                    "port": int(port),
                    "protocol": "socks",
                    "settings": {"auth": "noauth", "udp": False},
                }
            ],
            "outbounds": [outbound],
            "routing": {
                "domainStrategy": "AsIs",
                "rules": [{"type": "field", "inboundTag": ["in0"], "outboundTag": "out0"}],
            },
        }
        if metrics_port is not None:
            # Xray's metrics listener is loopback-only.  Inbound counters
            # describe what the local client sent and received, without
            # changing the outbound path used by the proxy.
            config["stats"] = {}
            config["policy"] = {
                "system": {
                    "statsInboundUplink": True,
                    "statsInboundDownlink": True,
                }
            }
            config["metrics"] = {"listen": "127.0.0.1:%d" % int(metrics_port)}
        return config

    def _write_config(
        self,
        server: Server,
        port: int,
        name: str,
        metrics_port: Optional[int] = None,
    ) -> Path:
        import json

        path = self.work_dir / name
        path.write_text(
            json.dumps(self.config_for(server, port, metrics_port), ensure_ascii=False),
            encoding="utf-8",
        )
        return path

    def validate(self, server: Server) -> None:
        exe = self.ensure()
        port = free_port()
        path = self._write_config(server, port, "check-%s.json" % uuid.uuid4().hex)
        try:
            result = subprocess.run(
                [str(exe), "run", "-test", "-c", str(path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=25,
                check=False,
            )
            if result.returncode != 0:
                output = result.stdout.decode("utf-8", "replace").strip()
                raise EngineError("Xray rejected this server: " + (output[-1200:] or "unknown error"))
        except subprocess.TimeoutExpired as exc:
            raise EngineError("Xray configuration check timed out") from exc
        finally:
            try:
                path.unlink()
            except OSError:
                pass

    def start(self, server: Server) -> XrayProcess:
        exe = self.ensure()
        self.validate(server)
        port = free_port()
        metrics_port = free_port()
        while metrics_port == port:
            metrics_port = free_port()
        config = self._write_config(
            server,
            port,
            "session-%s.json" % uuid.uuid4().hex,
            metrics_port=metrics_port,
        )
        log_path = self.work_dir / "xray-%s.log" % uuid.uuid4().hex
        log_handle = log_path.open("wb")
        kwargs: Dict[str, object] = {
            "stdout": log_handle,
            "stderr": subprocess.STDOUT,
        }
        if os.name == "nt":
            kwargs["creationflags"] = subprocess.CREATE_NO_WINDOW
        else:
            kwargs["start_new_session"] = True
        try:
            process = subprocess.Popen([str(exe), "run", "-c", str(config)], **kwargs)  # type: ignore[arg-type]
        except OSError as exc:
            log_handle.close()
            raise EngineError("Could not start Xray: %s" % exc) from exc
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            if process.poll() is not None:
                log_handle.flush()
                try:
                    detail = log_path.read_text(encoding="utf-8", errors="replace")[-1200:]
                except OSError:
                    detail = ""
                process.wait()
                log_handle.close()
                raise EngineError("Xray stopped during startup: " + detail)
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=0.3):
                    return XrayProcess(
                        process,
                        port,
                        config,
                        log_path,
                        log_handle,
                        metrics_port=metrics_port,
                    )
            except OSError:
                time.sleep(0.15)
        process.terminate()
        try:
            process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            process.kill()
        log_handle.close()
        raise EngineError("Xray did not open its local port")


class ProxyConnection:
    def __init__(self, server: Server, port: int, classic: Optional[ClassicTunnel] = None, xray: Optional[XrayProcess] = None):
        self.server = server
        self.port = port
        self.classic = classic
        self.xray = xray
        self.traffic = classic.traffic if classic is not None else TrafficMonitor(server.name, "xray")

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port

    @property
    def is_alive(self) -> bool:
        if self.classic is not None:
            return self.classic._httpd is not None
        if self.xray is not None:
            return self.xray.process.poll() is None
        return False

    def close(self) -> None:
        try:
            if self.classic is not None:
                self.classic.close()
            if self.xray is not None:
                self.xray.stop()
        finally:
            self.traffic.close()


def connect_server(server: Server, settings: Settings, xray: XrayManager) -> ProxyConnection:
    if server.kind == "xray":
        process = xray.start(server)
        return ProxyConnection(server, process.port, xray=process)
    tunnel = ClassicTunnel(server)
    try:
        tunnel.__enter__()
    except Exception:
        tunnel.close()
        raise
    return ProxyConnection(server, tunnel.port, classic=tunnel)


def _socks_connect(local_port: int, host: str, port: int, timeout: float) -> socket.socket:
    sock = socket.create_connection(("127.0.0.1", local_port), timeout=timeout)
    try:
        sock.settimeout(timeout)
        sock.sendall(b"\x05\x01\x00")
        if _recv_exact(sock, 2) != b"\x05\x00":
            raise EngineError("Local SOCKS5 listener rejected the connection")
        sock.sendall(b"\x05\x01\x00" + _encode_address(host) + struct.pack("!H", port))
        _read_socks_reply(sock)
        return sock
    except Exception:
        sock.close()
        raise


def _proxy_authority(value: str, default_port: Optional[int] = None) -> Tuple[str, int]:
    """Split an HTTP authority or Host header into host and port."""
    value = value.strip()
    if not value:
        raise EngineError("Invalid proxy authority")
    port: Optional[int] = None
    port_text: Optional[str] = None
    if value.startswith("["):
        end = value.find("]")
        if end < 0:
            raise EngineError("Invalid proxy authority")
        host = value[1:end]
        remainder = value[end + 1 :]
        if not remainder and default_port is not None:
            port = default_port
        elif remainder.startswith(":"):
            port_text = remainder[1:]
        else:
            raise EngineError("Invalid proxy authority")
    elif value.count(":") > 1:
        # IPv6 literals must use brackets when they include a port.  With a
        # default port, an unbracketed literal is unambiguous as a Host value.
        if default_port is None:
            raise EngineError("Invalid proxy authority")
        host, port = value, default_port
    else:
        host, separator, port_text = value.rpartition(":")
        if not separator:
            if default_port is None:
                raise EngineError("Invalid proxy authority")
            host, port = value, default_port
    if port is None:
        try:
            port = int(port_text)
        except (TypeError, ValueError) as exc:
            raise EngineError("Invalid proxy port") from exc
    if not host or not 1 <= port <= 65535:
        raise EngineError("Invalid proxy authority")
    return host, port


class _HttpProxyHandler(socketserver.BaseRequestHandler):
    """Small loopback HTTP proxy which forwards through the SOCKS tunnel."""

    def handle(self) -> None:
        client = self.request
        upstream: Optional[socket.socket] = None
        try:
            client.settimeout(15)
            raw = _recv_until(client, b"\r\n\r\n")
            head, rest = raw.split(b"\r\n\r\n", 1)
            lines = head.split(b"\r\n")
            parts = lines[0].decode("latin1").split()
            if len(parts) != 3:
                raise EngineError("Invalid HTTP proxy request")
            method, target, version = parts
            headers = []
            host_header = ""
            for line in lines[1:]:
                name = line.split(b":", 1)[0].strip().lower()
                if name in {b"proxy-connection", b"proxy-authorization"}:
                    continue
                if name == b"host" and b":" in line:
                    host_header = line.split(b":", 1)[1].strip().decode("latin1")
                headers.append(line)

            if method.upper() == "CONNECT":
                host, port = _proxy_authority(target)
                upstream = _socks_connect(self.server.socks_port, host, port, 15)  # type: ignore[attr-defined]
                client.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                if rest:
                    upstream.sendall(rest)
                _relay(client, upstream)
                return

            parsed = urlsplit(target)
            if parsed.scheme and parsed.hostname:
                if parsed.scheme not in {"http", "https"}:
                    raise EngineError("Unsupported HTTP proxy scheme")
                host = parsed.hostname
                port = parsed.port or (443 if parsed.scheme == "https" else 80)
                path = parsed.path or "/"
                if parsed.query:
                    path += "?" + parsed.query
            else:
                if not host_header:
                    raise EngineError("HTTP proxy request has no Host header")
                host, port = _proxy_authority(host_header, default_port=80)
                path = target
            upstream = _socks_connect(self.server.socks_port, host, port, 15)  # type: ignore[attr-defined]
            request_line = ("%s %s %s" % (method, path, version)).encode("latin1")
            upstream.sendall(b"\r\n".join([request_line] + headers) + b"\r\n\r\n")
            if rest:
                upstream.sendall(rest)
            _relay(client, upstream)
        except (EngineError, OSError, ValueError):
            try:
                client.sendall(
                    b"HTTP/1.1 502 Bad Gateway\r\n"
                    b"Content-Length: 0\r\nConnection: close\r\n\r\n"
                )
            except OSError:
                pass
        finally:
            if upstream is not None:
                try:
                    upstream.close()
                except OSError:
                    pass
            try:
                client.close()
            except OSError:
                pass


class _HttpProxyServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, address: Tuple[str, int], socks_port: int):
        self.socks_port = socks_port
        super().__init__(address, _HttpProxyHandler)


class HttpProxyBridge:
    """Expose an HTTP CONNECT endpoint for the operating-system proxy."""

    def __init__(self, socks_port: int):
        self.socks_port = int(socks_port)
        self._httpd: Optional[_HttpProxyServer] = None
        self._thread: Optional[threading.Thread] = None
        self.port = 0

    def __enter__(self) -> "HttpProxyBridge":
        self._httpd = _HttpProxyServer(("127.0.0.1", 0), self.socks_port)
        self.port = int(self._httpd.server_address[1])
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)
        self._thread.start()
        return self

    def __exit__(self, *_args) -> None:
        self.close()

    def close(self) -> None:
        httpd = self._httpd
        thread = self._thread
        self._httpd = None
        self._thread = None
        if httpd is None:
            return
        try:
            # shutdown() waits for serve_forever(); do not call it when a
            # thread failed to start or has already exited.
            if thread is not None and thread.is_alive():
                httpd.shutdown()
        finally:
            try:
                httpd.server_close()
            finally:
                if thread is not None:
                    thread.join(timeout=2)

    @property
    def proxy_url(self) -> str:
        return "http://127.0.0.1:%d" % self.port


def request_through_proxy(
    proxy_port: int,
    target_url: str,
    timeout: int = 12,
) -> Tuple[int, int, int]:
    """Return (HTTP status, elapsed ms, response bytes) through local SOCKS5."""

    parsed = urlsplit(target_url)
    if parsed.scheme not in {"http", "https"} or not parsed.hostname:
        raise EngineError("The test URL must be an HTTP or HTTPS URL")
    host = parsed.hostname
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
    path = parsed.path or "/"
    if parsed.query:
        path += "?" + parsed.query
    started = time.monotonic()
    sock = _socks_connect(proxy_port, host, port, timeout)
    try:
        if parsed.scheme == "https":
            context = ssl.create_default_context()
            sock = context.wrap_socket(sock, server_hostname=host)
        request = (
            "GET %s HTTP/1.1\r\nHost: %s\r\nUser-Agent: Arena-Proxy-Python/9.0\r\n"
            "Accept: */*\r\nConnection: close\r\n\r\n" % (path, host)
        )
        sock.sendall(request.encode("ascii"))
        response = _recv_until(sock, b"\r\n\r\n")
        status_line = response.split(b"\r\n", 1)[0].decode("latin1", "replace")
        parts = status_line.split()
        if len(parts) < 2 or not parts[1].isdigit():
            raise EngineError("Invalid HTTP response through proxy")
        status = int(parts[1])
        # Read a bounded amount so a slow/throttled server cannot hang the UI.
        body = response.split(b"\r\n\r\n", 1)[1]
        while len(body) < 65536:
            try:
                chunk = sock.recv(min(8192, 65536 - len(body)))
            except socket.timeout:
                break
            if not chunk:
                break
            body.extend(chunk)
        elapsed = max(1, int((time.monotonic() - started) * 1000))
        return status, elapsed, len(body)
    finally:
        try:
            sock.close()
        except OSError:
            pass


def test_server(
    server: Server,
    settings: Settings,
    xray: XrayManager,
    on_progress: Optional[Callable[[str], None]] = None,
) -> TestResult:
    connection: Optional[ProxyConnection] = None

    def report(stage: str) -> None:
        if on_progress is None:
            return
        try:
            on_progress(stage)
        except Exception:
            # Progress reporting is observational and must never change the
            # result of the actual connectivity test.
            pass

    try:
        report("connecting")
        connection = connect_server(server, settings, xray)
        report("requesting")
        status, elapsed, _bytes = request_through_proxy(
            connection.port, settings.test_url, settings.timeout
        )
        report("checking")
        # Any valid HTTP response proves that the tunnel carried traffic.  A
        # 4xx/5xx is still reported separately in the message for the user.
        ok = 200 <= status < 400
        message = "HTTP %d" % status
        if status >= 400:
            message += " (proxy reached, but the test page was not successful)"
        return TestResult(ok=ok, ping_ms=elapsed, http_status=status, message=message, elapsed_ms=elapsed)
    except (EngineError, OSError, ssl.SSLError, ValueError) as exc:
        return TestResult(ok=False, message=str(exc) or exc.__class__.__name__)
    finally:
        if connection is not None:
            connection.close()


@dataclass(frozen=True)
class Browser:
    name: str
    path: str
    kind: str


def find_browsers() -> List[Browser]:
    candidates: List[Tuple[str, str, str]] = []
    if os.name == "nt":
        local = os.environ.get("LOCALAPPDATA", "")
        program = os.environ.get("ProgramFiles", "")
        program_x86 = os.environ.get("ProgramFiles(x86)", "")
        candidates.extend(
            [
                ("Google Chrome", str(Path(program) / "Google/Chrome/Application/chrome.exe"), "chromium"),
                ("Google Chrome", str(Path(local) / "Google/Chrome/Application/chrome.exe"), "chromium"),
                ("Microsoft Edge", str(Path(program_x86) / "Microsoft/Edge/Application/msedge.exe"), "chromium"),
                ("Microsoft Edge", str(Path(program) / "Microsoft/Edge/Application/msedge.exe"), "chromium"),
                ("Brave", str(Path(program_x86) / "BraveSoftware/Brave-Browser/Application/brave.exe"), "chromium"),
                ("Brave", str(Path(local) / "BraveSoftware/Brave-Browser/Application/brave.exe"), "chromium"),
                ("Firefox", str(Path(program) / "Mozilla Firefox/firefox.exe"), "firefox"),
                ("Opera", str(Path(local) / "Programs/Opera/opera.exe"), "chromium"),
                ("Vivaldi", str(Path(local) / "Vivaldi/Application/vivaldi.exe"), "chromium"),
            ]
        )
    else:
        for name, executable, kind in (
            ("Google Chrome", "google-chrome", "chromium"),
            ("Chromium", "chromium", "chromium"),
            ("Firefox", "firefox", "firefox"),
        ):
            path = shutil.which(executable)
            if path:
                candidates.append((name, path, kind))
    result: List[Browser] = []
    seen = set()
    for name, path, kind in candidates:
        if path and Path(path).is_file() and path not in seen:
            seen.add(path)
            result.append(Browser(name, path, kind))
    return result


def launch_browser(
    browser: Browser,
    proxy_url: str,
    target_url: str,
    profile_dir: Path,
) -> subprocess.Popen:
    """Open a clean browser profile which follows the system proxy.

    ``proxy_url`` remains in the signature for compatibility with existing
    callers.  The caller activates SystemProxyManager before this function;
    no browser-specific proxy server or manual SOCKS preference is written.
    """
    del proxy_url
    profile_dir.mkdir(parents=True, exist_ok=True)
    # A fresh profile prevents an old manual proxy preference or a filter
    # bypass extension from overriding the operating-system setting.
    clean_profile = profile_dir / ("system-" + uuid.uuid4().hex)
    clean_profile.mkdir()
    if browser.kind == "firefox":
        (clean_profile / "user.js").write_text(
            "user_pref(\"network.proxy.type\", 5);\n"
            "user_pref(\"network.proxy.no_proxies_on\", \"localhost,127.0.0.1,::1\");\n"
            "user_pref(\"extensions.enabled\", false);\n",
            encoding="utf-8",
        )
        command = [browser.path, "-profile", str(clean_profile), "-no-remote", target_url]
    else:
        command = [
            browser.path,
            "--disable-extensions",
            "--user-data-dir=%s" % clean_profile,
            "--no-first-run",
            "--no-default-browser-check",
            target_url,
        ]
    try:
        return subprocess.Popen(command)
    except OSError as exc:
        raise EngineError("Could not open %s: %s" % (browser.name, exc)) from exc
