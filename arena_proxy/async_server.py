"""Shared asyncio listener lifecycle for loopback proxy servers.

A listener owns one event-loop thread.  Callers keep the synchronous
``with listener:`` API, while socket reads, writes and relays remain async and
are cancelled together when the application closes.
"""

from __future__ import annotations

import asyncio
import threading
from typing import Awaitable, Callable, Optional, Set, Tuple

from .diagnostics import write
from .net import EngineError


async def close_writer(writer: asyncio.StreamWriter) -> None:
    """Close a stream and reap its transport without blocking shutdown forever."""

    try:
        writer.close()
        await asyncio.wait_for(writer.wait_closed(), timeout=1)
    except Exception:
        # If the loop is already stopping, connection_lost may never get another
        # iteration.  Abort the transport as a deterministic final fallback.
        try:
            writer.transport.abort()
        except Exception:
            try:
                writer.close()
            except Exception:
                pass


async def relay(
    first_reader: asyncio.StreamReader,
    first_writer: asyncio.StreamWriter,
    second_reader: asyncio.StreamReader,
    second_writer: asyncio.StreamWriter,
    on_bytes: Optional[Callable[[int, int], None]] = None,
) -> None:
    """Relay two streams with backpressure, half-close and bounded cleanup."""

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
                except (OSError, RuntimeError, AttributeError, NotImplementedError):
                    pass
                return
            destination.write(data)
            await destination.drain()
            if on_bytes is not None:
                if outgoing:
                    on_bytes(len(data), 0)
                else:
                    on_bytes(0, len(data))

    tasks = [
        asyncio.create_task(pipe(first_reader, second_writer, True)),
        asyncio.create_task(pipe(second_reader, first_writer, False)),
    ]
    try:
        await asyncio.gather(*tasks)
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)


class _ListenerHandle:
    """Compatibility surface of the old ``socketserver`` listener."""

    def __init__(self, listener: "AsyncListener"):
        self._listener = listener

    @property
    def server_address(self) -> Tuple[str, int]:
        server = self._listener._server
        if server is not None and server.sockets:
            return server.sockets[0].getsockname()
        return ("127.0.0.1", self._listener.port)

    def shutdown(self) -> None:
        self._listener._request_close()

    def server_close(self) -> None:
        self._listener._request_close()


class AsyncListener:
    """Run an async client handler on a dedicated, closable event loop."""

    def __init__(
        self,
        client_handler: Callable[
            [asyncio.StreamReader, asyncio.StreamWriter], Awaitable[None]
        ],
        host: str = "127.0.0.1",
        log: Optional[Callable[[str], None]] = None,
    ):
        self._client_handler = client_handler
        self.host = host
        self.log = log
        self.port = 0
        self._httpd: Optional[_ListenerHandle] = None
        self._thread: Optional[threading.Thread] = None
        self._loop: Optional[asyncio.AbstractEventLoop] = None
        self._server: Optional[asyncio.AbstractServer] = None
        self._ready = threading.Event()
        self._closed = threading.Event()
        self._close_started = False
        self._state_lock = threading.RLock()
        self._writers: Set[asyncio.StreamWriter] = set()
        self._startup_error: Optional[BaseException] = None

    def __enter__(self) -> "AsyncListener":
        with self._state_lock:
            if self._closed.is_set():
                raise EngineError("The proxy listener is closed")
            if self._thread is not None:
                raise EngineError("The proxy listener is already started")
            self._loop = asyncio.new_event_loop()
            self._thread = threading.Thread(
                target=self._run, name="arena-async-listener", daemon=True
            )
            self._thread.start()
        if not self._ready.wait(5):
            self.close()
            raise EngineError("Proxy listener startup timed out")
        if self._startup_error is not None or self._httpd is None:
            error = self._startup_error
            self.close()
            if isinstance(error, EngineError):
                raise error
            raise EngineError("Could not start proxy listener: %s" % (error or "unknown error"))
        return self

    def __exit__(self, *_args) -> None:
        self.close()

    def _run(self) -> None:
        loop = self._loop
        if loop is None:
            self._ready.set()
            return
        started = False
        try:
            asyncio.set_event_loop(loop)
            self._server = loop.run_until_complete(
                asyncio.start_server(self._client_connected, self.host, 0)
            )
            self.port = int(self._server.sockets[0].getsockname()[1])
            self._httpd = _ListenerHandle(self)
            started = True
            if self.log is not None:
                write(self.log, "Async listener ready: local_port=%d" % self.port)
            self._ready.set()
            loop.run_forever()
        except Exception as exc:
            if not started:
                self._startup_error = exc
            elif self.log is not None:
                write(self.log, "Async listener stopped: %s: %s" % (exc.__class__.__name__, exc))
            self._ready.set()
        finally:
            self._httpd = None
            if self._server is not None:
                self._server.close()
                try:
                    loop.run_until_complete(
                        asyncio.wait_for(self._server.wait_closed(), timeout=1)
                    )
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
                        asyncio.wait_for(
                            asyncio.gather(*pending, return_exceptions=True), timeout=1
                        )
                    )
                except Exception:
                    pass
            remaining = list(self._writers)
            if remaining:
                try:
                    loop.run_until_complete(
                        asyncio.wait_for(
                            asyncio.gather(
                                *(close_writer(writer) for writer in remaining),
                                return_exceptions=True,
                            ),
                            timeout=1,
                        )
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
        loop = self._loop
        if loop is None:
            return

        async def finish_handlers() -> None:
            current = asyncio.current_task()
            tasks = [task for task in asyncio.all_tasks(loop) if task is not current]
            if tasks:
                try:
                    await asyncio.wait_for(
                        asyncio.gather(*tasks, return_exceptions=True), timeout=1
                    )
                except (asyncio.TimeoutError, RuntimeError):
                    pass
            loop.stop()

        # Closing a writer schedules connection_lost callbacks.  Give handler
        # cleanup a bounded chance to finish before cancelling anything.
        loop.create_task(finish_handlers())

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

    def track_writer(self, writer: asyncio.StreamWriter) -> None:
        """Include an upstream writer in shutdown, not just client sockets."""

        self._writers.add(writer)

    def untrack_writer(self, writer: asyncio.StreamWriter) -> None:
        self._writers.discard(writer)

    async def _client_connected(
        self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter
    ) -> None:
        self._writers.add(writer)
        try:
            await self._client_handler(reader, writer)
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            # A malformed client must not produce an unhandled task exception
            # or terminate the listener.  Handlers can provide more specific
            # protocol errors and replies themselves.
            if self.log is not None:
                write(
                    self.log,
                    "Async client error: %s: %s" % (exc.__class__.__name__, exc),
                )
        finally:
            await close_writer(writer)
            self._writers.discard(writer)

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port
