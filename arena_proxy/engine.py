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
from .http_proxy import HttpProxyBridge, _proxy_authority, _socks_connect
from .models import Server, Settings, TestResult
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
    """

    connection: Optional[ProxyConnection] = None
    started = time.monotonic()
    urls = settings.test_url_candidates()
    if not urls:
        return TestResult(ok=False, message="No connectivity test URL was configured")
    timeout = max(1, int(settings.timeout))
    # The configured timeout applies to the first request.  Fallbacks share a
    # separate, capped budget instead of multiplying the timeout by URL count.
    # The budget starts after tunnel setup, since Xray startup has its own
    # bounded startup timeout and should not consume the HTTP test budget.
    last_result = TestResult(ok=False, message="Connectivity test did not run")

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
        deadline = time.monotonic() + max(15.0, min(30.0, float(timeout) * 2.0))
        for index, target_url in enumerate(urls):
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                break
            attempt_timeout = max(0.1, min(float(timeout), remaining))
            report("requesting" if index == 0 else "retrying")
            try:
                status, elapsed, _bytes = request_through_proxy(
                    connection.port, target_url, attempt_timeout
                )
                report("checking")
                result = _response_result(status, elapsed)
            except (EngineError, OSError, ssl.SSLError, ValueError) as exc:
                result = TestResult(ok=False, message=str(exc) or exc.__class__.__name__)
            last_result = result
            if result.ok:
                return result
        last_result.elapsed_ms = max(
            last_result.elapsed_ms, int((time.monotonic() - started) * 1000)
        )
        return last_result
    except (EngineError, OSError, ssl.SSLError, ValueError) as exc:
        return TestResult(ok=False, message=str(exc) or exc.__class__.__name__)
    finally:
        if connection is not None:
            connection.close()
