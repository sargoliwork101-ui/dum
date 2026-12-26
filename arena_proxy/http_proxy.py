"""Loopback HTTP CONNECT bridge used by operating-system proxy backends."""

from __future__ import annotations

import socket
import socketserver
import struct
import threading
from typing import Optional, Tuple
from urllib.parse import urlsplit

from .net import (
    EngineError,
    _encode_address,
    _recv_exact,
    _recv_until,
    _read_socks_reply,
    _relay,
)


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
