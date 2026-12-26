"""Public connection API and compatibility facade for the proxy engine.

The implementation is split into focused modules; this module keeps the
historical imports used by the desktop UI and by existing integrations.
"""

from __future__ import annotations

import socket
import ssl
import subprocess  # Kept as a compatibility patch point for browser tests.
import time
from typing import Callable, Optional, Tuple
from urllib.parse import urlsplit

from .browser import Browser, find_browsers, launch_browser
from .classic import ClassicTunnel
from .diagnostics import current_log, emit
from .http_proxy import HttpProxyBridge, _proxy_authority, _socks_connect
from .models import Server, Settings, TestResult
from .runtime import RuntimeClosed, current_runtime

from .net import (
    EngineError,
    _encode_address,
    _recv_exact,
    _recv_until,
    _read_socks_address,
    _read_socks_reply,
    _relay,
    free_port,
)
from .traffic import TrafficMonitor
from .xray import XRAY_ASSETS, XRAY_VERSION, XrayManager, XrayProcess


class ProxyConnection:
    def __init__(
        self,
        server: Server,
        port: int,
        classic: Optional[ClassicTunnel] = None,
        xray: Optional[XrayProcess] = None,
    ):
        self.server = server
        self.port = port
        self.classic = classic
        self.xray = xray
        self.traffic = classic.traffic if classic is not None else TrafficMonitor(server.name, "xray")
        self._browser_bridge: Optional[HttpProxyBridge] = None
        self._runtime = current_runtime()

    @property
    def proxy_url(self) -> str:
        return "socks5://127.0.0.1:%d" % self.port

    def browser_proxy_url(self) -> str:
        """Return a private HTTP CONNECT bridge for browser-only mode."""

        if not self.is_alive:
            raise EngineError("The active tunnel is not running")
        if self._browser_bridge is None:
            bridge = HttpProxyBridge(self.port)
            try:
                bridge.__enter__()
            except Exception:
                bridge.close()
                raise
            self._browser_bridge = bridge
        return self._browser_bridge.proxy_url

    @property
    def is_alive(self) -> bool:
        if self.classic is not None:
            return self.classic._httpd is not None
        if self.xray is not None:
            return self.xray.process.poll() is None
        return False

    def close(self) -> None:
        try:
            if self._browser_bridge is not None:
                try:
                    self._browser_bridge.close()
                finally:
                    self._browser_bridge = None
        finally:
            try:
                if self.classic is not None:
                    self.classic.close()
                if self.xray is not None:
                    self.xray.stop()
            finally:
                try:
                    self.traffic.close()
                finally:
                    if self._runtime is not None:
                        self._runtime.unregister(self)


def _server_description(server: Server) -> str:
    """Return log metadata without serializing credentials or share links."""

    try:
        address = server.display_address
    except Exception:
        address = getattr(server, "address", "unknown")
    return "%s (%s)" % (address, getattr(server, "kind", "unknown"))


def connect_server(server: Server, settings: Settings, xray: XrayManager) -> ProxyConnection:
    """Start a local tunnel and report where each connection stage failed.

    When a front end has installed a runtime registry in this worker, both the
    starting process/listener and the resulting connection are registered.  A
    shutdown can therefore close a tunnel even before this function returns.
    """

    runtime = current_runtime()
    emit("Connect start: %s" % _server_description(server))
    try:
        if runtime is not None:
            runtime.raise_if_closed()
        if server.kind == "xray":
            process = xray.start(server)
            connection = None
            try:
                connection = ProxyConnection(server, process.port, xray=process)
                if runtime is not None:
                    runtime.register(connection)
                    # ProxyConnection now owns the process; do not retain a
                    # second registry entry after a normal connection closes.
                    runtime.unregister(process)
                emit("Xray tunnel ready: local_port=%d" % process.port)
                return connection
            except RuntimeClosed:
                if runtime is not None:
                    runtime.unregister(process)
                # register() already closed a late connection/process.
                raise
            except Exception:
                if runtime is not None:
                    runtime.unregister(process)
                if connection is not None:
                    connection.close()
                else:
                    process.stop()
                raise
        # ClassicTunnel captures the current worker's log sink so its handler
        # threads can report upstream errors as well.
        tunnel = ClassicTunnel(server, log=current_log())
        try:
            tunnel.__enter__()
            if runtime is not None:
                runtime.register(tunnel)
            connection = ProxyConnection(server, tunnel.port, classic=tunnel)
            if runtime is not None:
                runtime.register(connection)
                runtime.unregister(tunnel)
            emit("Classic tunnel ready: local_port=%d" % tunnel.port)
            return connection
        except RuntimeClosed:
            if runtime is not None:
                runtime.unregister(tunnel)
            # register() already closed a late tunnel/connection.
            raise
        except Exception:
            if runtime is not None:
                runtime.unregister(tunnel)
            tunnel.close()
            raise
    except Exception as exc:
        emit("Connect error: %s: %s" % (exc.__class__.__name__, exc))
        raise


def request_through_proxy(
    proxy_port: int,
    target_url: str,
    timeout: float = 12,
) -> Tuple[int, int, int]:
    """Return ``(status, elapsed_ms, bytes)`` within one absolute deadline."""

    parsed = urlsplit(target_url)
    if parsed.scheme not in {"http", "https"} or not parsed.hostname:
        raise EngineError("The test URL must be an HTTP or HTTPS URL")
    host = parsed.hostname
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
    path = parsed.path or "/"
    if parsed.query:
        path += "?" + parsed.query
    timeout = max(0.1, float(timeout))
    started = time.monotonic()
    deadline = started + timeout
    sock = _socks_connect(proxy_port, host, port, timeout)

    def set_remaining_timeout() -> None:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise socket.timeout("Proxy test timed out")
        sock.settimeout(remaining)

    try:
        if parsed.scheme == "https":
            set_remaining_timeout()
            context = ssl.create_default_context()
            sock = context.wrap_socket(sock, server_hostname=host)
        request = (
            "GET %s HTTP/1.1\r\nHost: %s\r\nUser-Agent: Arena-Proxy-Python/9.0\r\n"
            "Accept: */*\r\nConnection: close\r\n\r\n" % (path, host)
        )
        set_remaining_timeout()
        sock.sendall(request.encode("ascii"))
        response = _recv_until(sock, b"\r\n\r\n", deadline=deadline)
        status_line = response.split(b"\r\n", 1)[0].decode("latin1", "replace")
        parts = status_line.split()
        if len(parts) < 2 or not parts[1].isdigit():
            raise EngineError("Invalid HTTP response through proxy")
        status = int(parts[1])
        # Read a bounded amount so a slow/throttled server cannot hang the UI.
        body = response.split(b"\r\n\r\n", 1)[1]
        while len(body) < 65536:
            try:
                set_remaining_timeout()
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


def _response_result(status: int, elapsed: int) -> TestResult:
    """Turn an HTTP response into a result without hiding the status code."""

    ok = 200 <= status < 400
    message = "HTTP %d" % status
    if status >= 400:
        message += " (proxy reached, but the test page was not successful)"
    return TestResult(ok=ok, ping_ms=elapsed, http_status=status, message=message, elapsed_ms=elapsed)


def test_server(
    server: Server,
    settings: Settings,
    xray: XrayManager,
    on_progress: Optional[Callable[[str], None]] = None,
) -> TestResult:
    """Test one tunnel, trying fallback endpoints within a hard time budget.

    A proxy can be healthy while one particular test domain is blocked.  The
    primary URL remains the first choice; fallbacks are tried only after a
    failed connection or an unsuccessful HTTP response.  The whole operation
    has a bounded deadline so a slow or throttled network cannot hang a scan.
    Diagnostic events contain addresses and statuses, never share links or
    credentials.
    """

    connection: Optional[ProxyConnection] = None
    runtime = current_runtime()
    started = time.monotonic()
    urls = settings.test_url_candidates()
    timeout = max(1, int(settings.timeout))
    emit(
        "Test start: %s; timeout=%ds; urls=%s"
        % (_server_description(server), timeout, ", ".join(urls) or "none")
    )
    if not urls:
        emit("Test error: no connectivity test URL was configured")
        return TestResult(ok=False, message="No connectivity test URL was configured")
    # The configured timeout applies to the first request.  Fallbacks share a
    # separate, capped budget instead of multiplying the timeout by URL count.
    # The budget starts after tunnel setup, since Xray startup has its own
    # bounded startup timeout and should not consume the HTTP test budget.
    last_result = TestResult(ok=False, message="Connectivity test did not run")

    def report(stage: str) -> None:
        emit("Test stage: %s; stage=%s" % (_server_description(server), stage))
        if on_progress is None:
            return
        try:
            on_progress(stage)
        except Exception:
            # Progress reporting is observational and must never change the
            # result of the actual connectivity test.
            pass

    try:
        if runtime is not None:
            runtime.raise_if_closed()
        report("connecting")
        connection = connect_server(server, settings, xray)
        if runtime is not None:
            runtime.raise_if_closed()
        emit("Test tunnel ready: local_port=%d" % connection.port)
        deadline = time.monotonic() + max(15.0, min(30.0, float(timeout) * 2.0))
        for index, target_url in enumerate(urls):
            if runtime is not None:
                runtime.raise_if_closed()
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                emit("Test error: fallback deadline expired")
                break
            attempt_timeout = max(0.1, min(float(timeout), remaining))
            report("requesting" if index == 0 else "retrying")
            emit("Test request: %s; timeout=%.1fs" % (target_url, attempt_timeout))
            try:
                status, elapsed, byte_count = request_through_proxy(
                    connection.port, target_url, attempt_timeout
                )
                report("checking")
                emit(
                    "Test response: HTTP %d; elapsed=%dms; bytes=%d"
                    % (status, elapsed, byte_count)
                )
                result = _response_result(status, elapsed)
            except (EngineError, OSError, ssl.SSLError, ValueError) as exc:
                result = TestResult(ok=False, message=str(exc) or exc.__class__.__name__)
                emit("Test request error: %s: %s" % (exc.__class__.__name__, exc))
            last_result = result
            emit(
                "Test result: ok=%s; http_status=%d; ping=%dms"
                % (result.ok, result.http_status, result.ping_ms)
            )
            if result.ok:
                return result
        last_result.elapsed_ms = max(
            last_result.elapsed_ms, int((time.monotonic() - started) * 1000)
        )
        return last_result
    except (EngineError, OSError, ssl.SSLError, ValueError) as exc:
        emit("Test error: %s: %s" % (exc.__class__.__name__, exc))
        return TestResult(ok=False, message=str(exc) or exc.__class__.__name__)
    except Exception as exc:
        # Keep unexpected engine failures visible instead of silently losing
        # the only diagnostic clue in a background worker.
        emit("Test unexpected error: %s: %s" % (exc.__class__.__name__, exc))
        raise
    finally:
        if connection is not None:
            try:
                connection.close()
            except Exception as exc:
                emit("Test close error: %s: %s" % (exc.__class__.__name__, exc))
            emit("Test tunnel closed")
