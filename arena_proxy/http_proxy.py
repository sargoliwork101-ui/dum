"""Asynchronous loopback HTTP CONNECT bridge for browsers and OS proxies."""

from __future__ import annotations

import asyncio
import socket
import struct
from typing import Optional, Tuple
from urllib.parse import urlsplit

from .async_server import AsyncListener, close_writer, relay
from .async_wire import read_exact, read_socks_reply, read_until
from .net import EngineError, _encode_address, _recv_exact, _read_socks_reply


def _socks_connect(local_port: int, host: str, port: int, timeout: float) -> socket.socket:
    """Synchronous client helper retained for tests and external callers."""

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


class HttpProxyBridge(AsyncListener):
    """Expose an asynchronous HTTP CONNECT endpoint for the OS proxy."""

    def __init__(self, socks_port: int):
        self.socks_port = int(socks_port)
        super().__init__(self._handle_client, host="127.0.0.1")

    @property
    def proxy_url(self) -> str:
        return "http://127.0.0.1:%d" % self.port

    async def _connect_socks(
        self, host: str, port: int
    ) -> Tuple[asyncio.StreamReader, asyncio.StreamWriter]:
        try:
            reader, writer = await asyncio.wait_for(
                asyncio.open_connection("127.0.0.1", self.socks_port), timeout=15
            )
        except (OSError, asyncio.TimeoutError) as exc:
            raise EngineError("Could not connect to the local SOCKS5 tunnel") from exc
        self.track_writer(writer)
        try:
            writer.write(b"\x05\x01\x00")
            await writer.drain()
            if await read_exact(reader, 2) != b"\x05\x00":
                raise EngineError("Local SOCKS5 listener rejected the connection")
            writer.write(b"\x05\x01\x00" + _encode_address(host) + struct.pack("!H", port))
            await writer.drain()
            await read_socks_reply(reader)
            return reader, writer
        except BaseException:
            await close_writer(writer)
            self.untrack_writer(writer)
            raise

    async def _handle_client(
        self, client_reader: asyncio.StreamReader, client_writer: asyncio.StreamWriter
    ) -> None:
        if self._closed.is_set():
            return
        upstream_writer: Optional[asyncio.StreamWriter] = None
        response_started = False
        try:
            raw = await read_until(client_reader, b"\r\n\r\n")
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
                upstream_reader, upstream_writer = await self._connect_socks(host, port)
                client_writer.write(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                await client_writer.drain()
                response_started = True
                if rest:
                    upstream_writer.write(rest)
                    await upstream_writer.drain()
                await relay(client_reader, client_writer, upstream_reader, upstream_writer)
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
            upstream_reader, upstream_writer = await self._connect_socks(host, port)
            request_line = ("%s %s %s" % (method, path, version)).encode("latin1")
            upstream_writer.write(b"\r\n".join([request_line] + headers) + b"\r\n\r\n")
            await upstream_writer.drain()
            if rest:
                upstream_writer.write(rest)
                await upstream_writer.drain()
            await relay(client_reader, client_writer, upstream_reader, upstream_writer)
        except (EngineError, OSError, ValueError, asyncio.TimeoutError):
            if not response_started:
                try:
                    client_writer.write(
                        b"HTTP/1.1 502 Bad Gateway\r\n"
                        b"Content-Length: 0\r\nConnection: close\r\n\r\n"
                    )
                    await client_writer.drain()
                except (OSError, RuntimeError):
                    pass
        finally:
            if upstream_writer is not None:
                await close_writer(upstream_writer)
                self.untrack_writer(upstream_writer)
