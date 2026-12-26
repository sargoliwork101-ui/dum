"""Loopback SOCKS5 tunnel for classic HTTP and SOCKS5 upstream proxies."""

from __future__ import annotations

import base64
import socket
import socketserver
import struct
import threading
from typing import Callable, Optional, Tuple
from urllib.parse import unquote, urlsplit

from .diagnostics import current_log, write
from .models import Server
from .net import (
    EngineError,
    _encode_address,
    _recv_exact,
    _recv_until,
    _read_socks_address,
    _read_socks_reply,
    _relay,
)
from .traffic import TrafficMonitor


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
            log = getattr(self.server, "log", None)
            write(log, "Classic upstream dial: %s:%d" % (host, port))
            try:
                upstream = self.server.connect_upstream(host, port)  # type: ignore[attr-defined]
            except Exception as exc:
                write(
                    log,
                    "Classic upstream error: %s:%d; %s: %s"
                    % (host, port, exc.__class__.__name__, exc),
                )
                raise
            write(log, "Classic upstream connected: %s:%d" % (host, port))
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
        except (EngineError, OSError, ValueError) as exc:
            write(
                getattr(self.server, "log", None),
                "Classic tunnel error: %s: %s" % (exc.__class__.__name__, exc),
            )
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

    def __init__(
        self,
        address: Tuple[str, int],
        server: Server,
        traffic: Optional[TrafficMonitor] = None,
        log: Optional[Callable[[str], None]] = None,
    ):
        self.proxy_server = server
        self.traffic_monitor = traffic or TrafficMonitor(server.name, "classic")
        self.log = log
        super().__init__(address, _ClassicHandler)

    def connect_upstream(self, host: str, port: int) -> socket.socket:
        proxy = self.proxy_server
        write(self.log, "Classic upstream proxy: %s:%d" % (proxy.address, proxy.port))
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

    def __init__(
        self,
        server: Server,
        traffic: Optional[TrafficMonitor] = None,
        log: Optional[Callable[[str], None]] = None,
    ):
        self.server = server
        self.traffic = traffic or TrafficMonitor(server.name, "classic")
        self.log = log or current_log()
        self._httpd: Optional[_ClassicServer] = None
        self._thread: Optional[threading.Thread] = None
        self.port = 0

    def __enter__(self) -> "ClassicTunnel":
        self._httpd = _ClassicServer(
            ("127.0.0.1", 0), self.server, self.traffic, log=self.log
        )
        self.port = int(self._httpd.server_address[1])
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)
        self._thread.start()
        write(self.log, "Classic listener ready: local_port=%d" % self.port)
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
        write(self.log, "Classic listener closed")

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port
