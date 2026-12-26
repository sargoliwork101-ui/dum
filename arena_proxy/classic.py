"""Asynchronous loopback SOCKS5 tunnel for classic HTTP and SOCKS5 proxies.

The listener and all relay work run on one dedicated asyncio event loop.  The
public ``ClassicTunnel`` facade remains synchronous for the web/desktop front
ends, while network I/O no longer depends on one thread per connection.
"""

from __future__ import annotations

import asyncio
import base64
import struct
from typing import Optional, Tuple
from urllib.parse import unquote, urlsplit

from .async_server import AsyncListener, close_writer, relay
from .async_wire import (
    read_address as _read_address,
    read_exact as _read_exact,
    read_socks_reply,
    read_until as _read_until,
    send_socks_reply as _send_reply,
)
from .diagnostics import current_log, write
from .models import Server
from .net import EngineError, _encode_address
from .traffic import TrafficMonitor


class ClassicTunnel(AsyncListener):
    """A loopback SOCKS5 listener which forwards through one classic proxy."""

    def __init__(self, server: Server, traffic: Optional[TrafficMonitor] = None, log=None):
        self.server = server
        self.traffic = traffic or TrafficMonitor(server.name, "classic")
        self.log = log or current_log()
        super().__init__(self._handle_client, host="127.0.0.1", log=self.log)

    def close(self) -> None:
        was_closed = self._closed.is_set()
        super().close()
        self.traffic.close()
        if not was_closed:
            write(self.log, "Classic listener closed")

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port

    async def _connect_upstream(
        self, host: str, port: int
    ) -> Tuple[asyncio.StreamReader, asyncio.StreamWriter, bytes]:
        proxy = self.server
        parsed = urlsplit(proxy.link or proxy.url)
        username = unquote(parsed.username or "")
        password = unquote(parsed.password or "")
        try:
            reader, writer = await asyncio.wait_for(
                asyncio.open_connection(proxy.address, proxy.port), timeout=15
            )
        except (OSError, asyncio.TimeoutError) as exc:
            raise EngineError("Could not connect to the upstream proxy") from exc
        self.track_writer(writer)
        try:
            if proxy.kind == "http":
                authority = host if ":" not in host else "[" + host + "]"
                request = (
                    "CONNECT %s:%d HTTP/1.1\r\nHost: %s:%d\r\n"
                    % (authority, port, authority, port)
                )
                if username:
                    token = base64.b64encode((username + ":" + password).encode()).decode()
                    request += "Proxy-Authorization: Basic %s\r\n" % token
                request += "Proxy-Connection: Keep-Alive\r\n\r\n"
                writer.write(request.encode("ascii"))
                await writer.drain()
                raw = await _read_until(reader, b"\r\n\r\n")
                head, rest = raw.split(b"\r\n\r\n", 1)
                status = head.split(b"\r\n", 1)[0]
                if b" 200 " not in status and not status.endswith(b" 200"):
                    raise EngineError(
                        "HTTP proxy CONNECT failed: " + status.decode("latin1", "replace")
                    )
                return reader, writer, rest

            if username:
                writer.write(b"\x05\x02\x00\x02")
                await writer.drain()
                selection = await _read_exact(reader, 2)
                if selection[0] != 5 or selection[1] not in {0, 2}:
                    raise EngineError("SOCKS5 authentication was rejected")
                if selection[1] == 2:
                    user_bytes = username.encode("utf-8")
                    pass_bytes = password.encode("utf-8")
                    if len(user_bytes) > 255 or len(pass_bytes) > 255:
                        raise EngineError("SOCKS5 credentials are too long")
                    writer.write(
                        b"\x01" + bytes([len(user_bytes)]) + user_bytes
                        + bytes([len(pass_bytes)]) + pass_bytes
                    )
                    await writer.drain()
                    if await _read_exact(reader, 2) != b"\x01\x00":
                        raise EngineError("SOCKS5 authentication failed")
            else:
                writer.write(b"\x05\x01\x00")
                await writer.drain()
                if await _read_exact(reader, 2) != b"\x05\x00":
                    raise EngineError("SOCKS5 proxy rejected no-auth login")
            writer.write(b"\x05\x01\x00" + _encode_address(host) + struct.pack("!H", port))
            await writer.drain()
            await read_socks_reply(reader)
            return reader, writer, b""
        except BaseException:
            await close_writer(writer)
            self.untrack_writer(writer)
            raise

    async def _relay(
        self,
        client_reader: asyncio.StreamReader,
        client_writer: asyncio.StreamWriter,
        upstream_reader: asyncio.StreamReader,
        upstream_writer: asyncio.StreamWriter,
        event_id: str,
    ) -> None:
        await relay(
            client_reader,
            client_writer,
            upstream_reader,
            upstream_writer,
            on_bytes=lambda up, down: self.traffic.add_bytes(event_id, up, down),
        )

    async def _handle_client(
        self, client_reader: asyncio.StreamReader, client_writer: asyncio.StreamWriter
    ) -> None:
        if self._closed.is_set():
            return
        upstream_writer: Optional[asyncio.StreamWriter] = None
        event_id: Optional[str] = None
        reply_sent = False
        status = "error"
        try:
            version, count = await _read_exact(client_reader, 2)
            if version != 5:
                raise EngineError("Invalid SOCKS version")
            methods = await _read_exact(client_reader, count)
            if 0 not in methods:
                await _send_reply(client_writer, 0xFF)
                return
            client_writer.write(b"\x05\x00")
            await client_writer.drain()
            header = await _read_exact(client_reader, 4)
            if header[0] != 5:
                raise EngineError("Invalid SOCKS version")
            host = await _read_address(client_reader, header[3])
            port = struct.unpack("!H", await _read_exact(client_reader, 2))[0]
            if header[1] != 1:
                await _send_reply(client_writer, 0x07)
                return
            authority = host if ":" not in host else "[" + host + "]"
            event_id = self.traffic.begin("%s:%d" % (authority, port))
            upstream_reader, upstream_writer, rest = await self._connect_upstream(host, port)
            self.traffic.connected(event_id)
            await _send_reply(client_writer, 0)
            reply_sent = True
            if rest:
                client_writer.write(rest)
                await client_writer.drain()
                self.traffic.add_bytes(event_id, downlink=len(rest))
            await self._relay(
                client_reader, client_writer, upstream_reader, upstream_writer, event_id
            )
            status = "done"
        except (EngineError, OSError, ValueError, asyncio.TimeoutError) as exc:
            write(
                self.log,
                "Classic tunnel error: %s: %s" % (exc.__class__.__name__, exc),
            )
            if not reply_sent:
                try:
                    await _send_reply(client_writer, 0x05)
                except (OSError, RuntimeError):
                    pass
        finally:
            if event_id is not None:
                self.traffic.finish(event_id, status)
            if upstream_writer is not None:
                await close_writer(upstream_writer)
                self.untrack_writer(upstream_writer)

    @property
    def _httpd_server(self):
        """Compatibility alias for code which used the old private server."""

        return self._httpd
