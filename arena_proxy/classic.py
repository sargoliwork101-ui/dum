"""Asynchronous loopback SOCKS5 tunnel for classic HTTP and SOCKS5 proxies.

The listener and all relay work run on one dedicated asyncio event loop.  The
public ``ClassicTunnel`` facade remains synchronous for the web/desktop front
ends, while network I/O no longer depends on one thread per connection.
"""

from __future__ import annotations

import asyncio
import base64
import socket
import struct
import threading
from typing import Optional, Tuple
from urllib.parse import unquote, urlsplit

from .diagnostics import current_log, write
from .models import Server
from .net import EngineError, _encode_address
from .traffic import TrafficMonitor


async def _read_exact(reader: asyncio.StreamReader, length: int) -> bytes:
    try:
        return await asyncio.wait_for(reader.readexactly(length), timeout=15)
    except asyncio.IncompleteReadError as exc:
        raise EngineError("The proxy closed the connection") from exc


async def _read_until(
    reader: asyncio.StreamReader,
    marker: bytes,
    limit: int = 65536,
) -> bytes:
    data = bytearray()
    loop = asyncio.get_running_loop()
    deadline = loop.time() + 15
    while marker not in data:
        remaining = deadline - loop.time()
        if remaining <= 0:
            raise asyncio.TimeoutError("Proxy response timed out")
        chunk = await asyncio.wait_for(reader.read(4096), timeout=remaining)
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
        if len(data) > limit:
            raise EngineError("Proxy response headers are too large")
    return bytes(data)


async def _read_address(reader: asyncio.StreamReader, atyp: int) -> str:
    if atyp == 1:
        return socket.inet_ntoa(await _read_exact(reader, 4))
    if atyp == 4:
        return socket.inet_ntop(socket.AF_INET6, await _read_exact(reader, 16))
    if atyp == 3:
        length = (await _read_exact(reader, 1))[0]
        try:
            return (await _read_exact(reader, length)).decode("idna")
        except UnicodeError as exc:
            raise EngineError("Invalid domain name in SOCKS request") from exc
    raise EngineError("Unsupported SOCKS address type")


async def _send_reply(writer: asyncio.StreamWriter, code: int) -> None:
    writer.write(b"\x05" + bytes([code]) + b"\x00\x01\x00\x00\x00\x00\x00\x00")
    await writer.drain()


class _ServerHandle:
    """Small compatibility handle for callers that inspected ``_httpd``."""

    def __init__(self, tunnel: "ClassicTunnel"):
        self._tunnel = tunnel

    @property
    def server_address(self) -> Tuple[str, int]:
        server = self._tunnel._server
        if server is not None and server.sockets:
            return server.sockets[0].getsockname()
        return ("127.0.0.1", self._tunnel.port)

    def shutdown(self) -> None:
        self._tunnel._request_close()

    def server_close(self) -> None:
        self._tunnel._request_close()


class ClassicTunnel:
    """A loopback SOCKS5 listener which forwards through one classic proxy."""

    def __init__(self, server: Server, traffic: Optional[TrafficMonitor] = None, log=None):
        self.server = server
        self.traffic = traffic or TrafficMonitor(server.name, "classic")
        self.log = log or current_log()
        self._httpd = None
        self._thread: Optional[threading.Thread] = None
        self._loop: Optional[asyncio.AbstractEventLoop] = None
        self._server: Optional[asyncio.AbstractServer] = None
        self._ready = threading.Event()
        self._closed = threading.Event()
        self._close_started = False
        self._state_lock = threading.RLock()
        self._writers = set()
        self._startup_error: Optional[BaseException] = None
        self.port = 0

    def __enter__(self) -> "ClassicTunnel":
        with self._state_lock:
            if self._closed.is_set():
                raise EngineError("The classic tunnel is closed")
            if self._thread is not None:
                raise EngineError("The classic tunnel is already started")
            self._loop = asyncio.new_event_loop()
            self._thread = threading.Thread(
                target=self._run, name="arena-classic-tunnel", daemon=True
            )
            self._thread.start()
        if not self._ready.wait(5):
            self.close()
            raise EngineError("Classic listener startup timed out")
        if self._startup_error is not None or self._httpd is None:
            error = self._startup_error
            self.close()
            if isinstance(error, EngineError):
                raise error
            raise EngineError("Could not start classic listener: %s" % (error or "unknown error"))
        return self

    def __exit__(self, *_args) -> None:
        self.close()

    def _run(self) -> None:
        loop = self._loop
        if loop is None:
            self._ready.set()
            return
        try:
            asyncio.set_event_loop(loop)
            self._server = loop.run_until_complete(
                asyncio.start_server(self._handle_client, "127.0.0.1", 0)
            )
            self.port = int(self._server.sockets[0].getsockname()[1])
            self._httpd = _ServerHandle(self)
            write(self.log, "Classic listener ready: local_port=%d" % self.port)
            self._ready.set()
            loop.run_forever()
        except Exception as exc:
            self._startup_error = exc
            self._ready.set()
        finally:
            self._httpd = None
            if self._server is not None:
                self._server.close()
                try:
                    loop.run_until_complete(self._server.wait_closed())
                except Exception:
                    pass
            for writer in list(self._writers):
                try:
                    writer.close()
                except Exception:
                    pass
            pending = asyncio.all_tasks(loop)
            for task in pending:
                task.cancel()
            if pending:
                try:
                    loop.run_until_complete(
                        asyncio.wait_for(asyncio.gather(*pending, return_exceptions=True), timeout=1)
                    )
                except Exception:
                    pass
            loop.close()
            self._ready.set()

    def _request_close(self) -> None:
        self._closed.set()
        loop = self._loop
        if loop is None or loop.is_closed():
            return
        try:
            loop.call_soon_threadsafe(self._close_on_loop)
        except RuntimeError:
            pass

    def _close_on_loop(self) -> None:
        if self._close_started:
            return
        self._close_started = True
        if self._server is not None:
            self._server.close()
        for writer in list(self._writers):
            try:
                writer.close()
            except Exception:
                pass
        # Let already queued socket callbacks run once before ending the loop.
        self._loop.call_later(0.05, self._loop.stop)

    def close(self) -> None:
        self._request_close()
        thread = self._thread
        if thread is not None and thread is not threading.current_thread():
            thread.join(timeout=3)
            if thread.is_alive() and self._loop is not None:
                try:
                    self._loop.call_soon_threadsafe(self._loop.stop)
                except RuntimeError:
                    pass
                thread.join(timeout=1)
        with self._state_lock:
            self._httpd = None
        self.traffic.close()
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
            header = await _read_exact(reader, 4)
            if header[0] != 5 or header[1] != 0:
                raise EngineError("The upstream SOCKS5 proxy rejected the connection")
            await _read_address(reader, header[3])
            await _read_exact(reader, 2)
            return reader, writer, b""
        except Exception:
            writer.close()
            raise

    async def _relay(
        self,
        client_reader: asyncio.StreamReader,
        client_writer: asyncio.StreamWriter,
        upstream_reader: asyncio.StreamReader,
        upstream_writer: asyncio.StreamWriter,
        event_id: str,
    ) -> None:
        async def pipe(
            source: asyncio.StreamReader,
            destination: asyncio.StreamWriter,
            outgoing: bool,
        ) -> None:
            while True:
                data = await source.read(65536)
                if not data:
                    try:
                        destination.write_eof()
                        await destination.drain()
                    except (OSError, RuntimeError, AttributeError):
                        pass
                    return
                destination.write(data)
                await destination.drain()
                if outgoing:
                    self.traffic.add_bytes(event_id, uplink=len(data))
                else:
                    self.traffic.add_bytes(event_id, downlink=len(data))

        tasks = [
            asyncio.create_task(pipe(client_reader, upstream_writer, True)),
            asyncio.create_task(pipe(upstream_reader, client_writer, False)),
        ]
        try:
            await asyncio.gather(*tasks)
        finally:
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)

    async def _handle_client(
        self, client_reader: asyncio.StreamReader, client_writer: asyncio.StreamWriter
    ) -> None:
        if self._closed.is_set():
            client_writer.close()
            return
        self._writers.add(client_writer)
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
            self._writers.add(upstream_writer)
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
                self._writers.discard(upstream_writer)
                try:
                    upstream_writer.close()
                except Exception:
                    pass
            self._writers.discard(client_writer)
            try:
                client_writer.close()
            except Exception:
                pass

    @property
    def _httpd_server(self):
        """Compatibility alias for code which used the old private server."""

        return self._httpd
