"""Small standard-library web front end for the Python proxy manager.

The browser talks only to relative ``/api`` URLs on this same server.  The
server is loopback-only by default; the preview launcher can explicitly select
``0.0.0.0`` when a remote preview is needed.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import threading
import time
import uuid
import webbrowser
from collections import deque
from datetime import datetime
from http.server import ThreadingHTTPServer
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple
from urllib.request import urlopen

from .diagnostics import capture
from .discovery import discover_servers
from .http_client import download_list_with_mirrors
from .engine import (
    EngineError,
    ProxyConnection,
    XrayManager,
    connect_server,
    find_browsers,
    launch_browser,
    test_server,
)
from .models import Server, Settings, TestResult
from .runtime import RuntimeRegistry, use_runtime
from .store import ServerStore, app_data_dir
from .system_proxy import SystemProxyManager, SystemProxyUnavailable
from .traffic import TrafficMonitor, read_xray_metrics
from .web_http import STATIC_DIR, WebRequestHandler, _bool


# A page can be throttled by the browser when it is in the background.  The
# beacon/pagehide request is only a fast path; these server-side deadlines are
# the fallback when that request is lost or the browser crashes.
BROWSER_SESSION_TIMEOUT = 90.0
# A reload gets a short grace period; graceful close restores the OS proxy
# immediately while retaining the tunnel for that period.
BROWSER_CLOSE_GRACE = 1.0
BROWSER_MONITOR_INTERVAL = 1.0
# Browser discovery walks executable paths.  State is polled frequently, so
# cache the names briefly instead of repeating filesystem checks on every poll.
BROWSER_CACHE_SECONDS = 5.0


def _program_dir() -> Path:
    candidate = Path(__file__).resolve().parent.parent
    try:
        candidate.mkdir(parents=True, exist_ok=True)
        # Avoid leaving a probe file in the project just to detect writability.
        if not os.access(candidate, os.W_OK):
            return app_data_dir()
        return candidate
    except OSError:
        return app_data_dir()


def _server_dict(server: Server) -> Dict[str, Any]:
    return {
        "id": server.id,
        "name": server.name,
        "kind": server.kind,
        "protocol": server.protocol_label,
        "address": server.display_address,
        "ping": None if server.ping >= 99999 else server.ping,
        "status": server.status,
        "country": server.country,
        "last_success": server.last_success,
        "own": server.own,
    }


class WebState:
    """Thread-safe state shared by the HTTP handler and worker threads."""

    def __init__(
        self,
        base_dir: Optional[Path] = None,
        settings_path: Optional[Path] = None,
        session_timeout: float = BROWSER_SESSION_TIMEOUT,
        close_grace: float = BROWSER_CLOSE_GRACE,
        system_proxy: Optional[SystemProxyManager] = None,
    ):
        # Keep test and portable installations isolated.  In the normal
        # launcher the saved lists stay next to My-Proxy.py, while settings,
        # Xray and browser profiles remain in the user data directory.
        self.base_dir = Path(base_dir) if base_dir is not None else _program_dir()
        if settings_path is None:
            settings_path = (
                self.base_dir / "settings.json"
                if base_dir is not None
                else app_data_dir() / "settings.json"
            )
        self.store = ServerStore(self.base_dir, settings_path)
        self.settings: Settings = self.store.settings
        self.lock = threading.RLock()
        self.current: Optional[ProxyConnection] = None
        self._connection_target = "system"
        self._connection_browser = ""
        self.system_proxy = system_proxy if system_proxy is not None else SystemProxyManager()
        self._system_proxy_token: Optional[int] = None
        self._system_proxy_error: Optional[str] = None
        self._system_proxy_suspended = False
        self._connection_generation = 0
        # API-only users keep the original behavior until a browser page opts
        # into a named session.  Each tab has its own record; closing one tab
        # must not be able to close a newer tab's session or tunnel.
        self.browser_session_active = True
        self.browser_session_id = ""
        self.browser_sessions: Dict[str, Dict[str, Any]] = {}
        self._browser_tracking = False
        self.session_timeout = max(0.1, float(session_timeout))
        self.close_grace = max(0.0, float(close_grace))
        self.lifecycle_interval = BROWSER_MONITOR_INTERVAL
        self._lifecycle_enabled = False
        self._lifecycle_stop = threading.Event()
        self._lifecycle_wakeup = threading.Event()
        self._lifecycle_thread: Optional[threading.Thread] = None
        self._shutdown_callback: Optional[Callable[[], None]] = None
        self._shutdown_requested = False
        self.logs = deque(maxlen=600)
        self.jobs: Dict[str, Dict[str, Any]] = {}
        self._runtime = RuntimeRegistry(on_error=self.log)
        self._browser_cache_lock = threading.Lock()
        self._browser_names_cache: List[str] = []
        self._browser_names_cache_at = 0.0
        self._last_traffic: Optional[Dict[str, Any]] = None
        xray_dir = self.base_dir / "xray" if base_dir is not None else app_data_dir() / "xray"
        self.xray = XrayManager(xray_dir, self.settings, self.log)
        self.log("Arena Proxy Python is ready.")

    def log(self, message: str) -> None:
        line = "%s  %s" % (datetime.now().strftime("%H:%M:%S"), message)
        with self.lock:
            self.logs.append(line)

    def _find(self, identifier: str) -> Optional[Server]:
        for server in self.store.servers.values():
            if server.id == identifier or server.url == identifier:
                return server
        return None

    @staticmethod
    def _traffic_monitor(connection: Optional[ProxyConnection]) -> Optional[TrafficMonitor]:
        if connection is None:
            return None
        monitor = getattr(connection, "traffic", None)
        return monitor if isinstance(monitor, TrafficMonitor) else None

    def _remember_traffic(self, connection: ProxyConnection) -> None:
        """Keep the final counters when a tunnel is closed or replaced."""
        monitor = self._traffic_monitor(connection)
        if monitor is not None:
            monitor.close()
            self._last_traffic = monitor.snapshot(active=False)

    def _restore_system_proxy(self, token: Optional[int]) -> bool:
        if token is None:
            try:
                # Also retry a partially failed first activation, which may
                # have a saved snapshot but no token returned to the caller.
                self.system_proxy.close()
            except Exception as exc:
                self.log("Could not restore system proxy settings: %s" % exc)
                return False
            return True
        try:
            self.system_proxy.restore(token)
        except Exception as exc:
            # Keep the token so a later disconnect can retry restoration.
            self.log("Could not restore system proxy settings: %s" % exc)
            return False
        if self._system_proxy_token == token:
            self._system_proxy_token = None
        return True

    def _suspend_system_proxy(self) -> bool:
        """Restore OS proxy settings while retaining a reloadable tunnel."""

        with self.lock:
            if self._system_proxy_suspended:
                return True
            if (
                self.current is None
                or self._system_proxy_token is None
                or self._connection_target == "browser"
            ):
                return True
            try:
                # close() restores the saved backend snapshot even when the
                # token is stale.  Keep current alive for a possible reload.
                self.system_proxy.close()
            except Exception as exc:
                self._system_proxy_error = "Could not suspend system proxy: %s" % exc
                self.log(self._system_proxy_error)
                return False
            self._system_proxy_token = None
            self._system_proxy_suspended = True
            self._system_proxy_error = None
            self.log("System proxy restored while the last page is closing; tunnel retained for reload.")
            return True

    def _resume_system_proxy(self) -> bool:
        """Reattach a retained tunnel when a replacement page becomes active."""

        with self.lock:
            if not self._system_proxy_suspended:
                return True
            connection = self.current
            if connection is None or self._connection_target == "browser":
                self._system_proxy_suspended = False
                return True
            if self._system_proxy_token is not None:
                self._system_proxy_suspended = False
                return True
            try:
                token = self.system_proxy.activate(connection.proxy_url)
            except Exception as exc:
                self._system_proxy_error = "Could not resume system proxy: %s" % exc
                self.log(self._system_proxy_error)
                # Do not leave an apparently active tunnel while the OS proxy
                # is disabled.  The user can explicitly reconnect afterward.
                try:
                    self.disconnect()
                except Exception as cleanup_exc:
                    self.log("Could not clean up after failed proxy resume: %s" % cleanup_exc)
                return False
            self._system_proxy_token = token
            self._system_proxy_suspended = False
            self._system_proxy_error = None
            self.log("System proxy resumed for the active page.")
            return True

    def _traffic_snapshot(self, connection: Optional[ProxyConnection]) -> Dict[str, Any]:
        monitor = self._traffic_monitor(connection)
        if monitor is None:
            with self.lock:
                previous = self._last_traffic
            if previous is None:
                return TrafficMonitor.empty_snapshot()
            result = dict(previous)
            result.update({"active": False, "uplink_rate": 0, "downlink_rate": 0, "active_connections": 0})
            return result

        alive = bool(getattr(connection, "is_alive", False))
        if not alive:
            monitor.close()
        metrics = None
        xray = getattr(connection, "xray", None)
        metrics_port = getattr(xray, "metrics_port", None) if xray is not None else None
        if isinstance(metrics_port, int) and not isinstance(metrics_port, bool):
            # This is a loopback-only read with a short timeout.  Keep it out
            # of the state lock so a slow metrics endpoint cannot block jobs.
            metrics = read_xray_metrics(metrics_port)
        result = monitor.snapshot(active=alive, xray_metrics=metrics)
        with self.lock:
            if self.current is connection:
                self._last_traffic = result
        return result

    def _prune_current(self) -> None:
        """Do not leave a dead Xray/classic tunnel looking connected."""
        current = self.current
        if current is not None and not getattr(current, "is_alive", True):
            token = self._system_proxy_token
            self._remember_traffic(current)
            self.current = None
            try:
                current.close()
            finally:
                self._runtime.unregister(current)
                self._restore_system_proxy(token)
            self._system_proxy_error = None
            self.log("The active tunnel stopped; connection state was cleared.")

    def _sync_browser_session_locked(self) -> None:
        """Update the compatibility fields from the per-tab session map."""
        if not self._browser_tracking:
            # Before the first page opens, API-only callers retain the old
            # behavior and can use the web API without a browser session.
            self.browser_session_active = True
            self.browser_session_id = ""
            return
        active = next(
            (identifier for identifier, session in self.browser_sessions.items()
             if session["status"] == "active"),
            "",
        )
        self.browser_session_active = bool(active)
        self.browser_session_id = active

    def open_session(self, session_id: str) -> str:
        identifier = str(session_id or "").strip()
        if not identifier:
            identifier = uuid.uuid4().hex
        if len(identifier) > 128:
            raise ValueError("Browser session id is too long.")
        with self.lock:
            if self._shutdown_requested:
                raise EngineError("The application server is closing; restart it and reopen the page.")
            self._browser_tracking = True
            self.browser_sessions[identifier] = {
                "status": "active",
                "last_seen": time.monotonic(),
                "close_at": None,
                "close_reason": "",
            }
            # Closed records are only needed while a graceful close is being
            # resolved.  Do not let repeated reloads grow this map forever.
            for old_id, old in list(self.browser_sessions.items()):
                if old["status"] == "closed":
                    del self.browser_sessions[old_id]
            self._sync_browser_session_locked()
        self._lifecycle_wakeup.set()
        if not self._resume_system_proxy():
            raise EngineError("Could not restore the system proxy; connect again before browsing.")
        self.log("Browser session opened.")
        return identifier

    def heartbeat_session(self, session_id: str) -> bool:
        """Refresh a page's liveness without relying on an unload event."""
        identifier = str(session_id or "").strip()
        with self.lock:
            if not identifier or self._shutdown_requested:
                return False
            session = self.browser_sessions.get(identifier)
            if session is None:
                return False
            # Once pagehide explicitly closes a tab, a late in-flight
            # heartbeat must not resurrect it.  Normal reloads use a new ID;
            # BFCache restoration explicitly calls open_session instead.
            # Timeout recovery may still reactivate a transiently silent page.
            if session["status"] in {"closing", "closed"} and session.get("close_reason") == "pagehide":
                return False
            # A heartbeat can also cancel a timeout close if navigation was
            # canceled or the page was restored from the browser cache.
            session.update({
                "status": "active",
                "last_seen": time.monotonic(),
                "close_at": None,
                "close_reason": "",
            })
            self._browser_tracking = True
            self._sync_browser_session_locked()
        self._lifecycle_wakeup.set()
        if not self._resume_system_proxy():
            return False
        return True

    def session_is_active(self, session_id: str) -> bool:
        identifier = str(session_id or "").strip()
        with self.lock:
            if not identifier:
                return self.browser_session_active
            session = self.browser_sessions.get(identifier)
            return bool(session and session["status"] == "active")

    def _commit_shutdown_locked(self) -> Optional[Callable[[], None]]:
        """Commit last-page shutdown while holding ``self.lock``."""

        if self._shutdown_requested:
            return None
        self._shutdown_requested = True
        self.browser_session_active = False
        self.browser_session_id = ""
        return self._shutdown_callback

    def close_session(self, session_id: str, graceful: bool = False) -> bool:
        """Close one tab, then stop the app when the last tab is gone.

        ``graceful`` is used by ``pagehide`` so a reload can open a replacement
        session during the grace period without losing the tunnel.  The normal
        API path remains immediate for compatibility with API-only callers.
        """
        identifier = str(session_id or "").strip()
        shutdown_callback: Optional[Callable[[], None]] = None
        should_suspend = False
        with self.lock:
            session = self.browser_sessions.get(identifier)
            if not identifier or session is None:
                return False
            now = time.monotonic()
            session.update({
                "status": "closing",
                "last_seen": now,
                "close_at": now + (self.close_grace if graceful else 0.0),
                "close_reason": "pagehide",
            })
            active = any(item["status"] == "active" for item in self.browser_sessions.values())
            self._sync_browser_session_locked()
            should_disconnect = not active and (not self._lifecycle_enabled or not graceful)
            should_suspend = (
                not active and graceful and self._lifecycle_enabled and not should_disconnect
            )
            if should_disconnect and self._lifecycle_enabled and not active:
                # A non-graceful close is intentional: stop the HTTP server as
                # well as the tunnel instead of leaving a dead proxy behind.
                shutdown_callback = self._commit_shutdown_locked()
            if not self._lifecycle_enabled:
                # There is no monitor in API-only/embedded use.  Forget the
                # closed record immediately; stale close requests are no-ops.
                self.browser_sessions.pop(identifier, None)
                self._sync_browser_session_locked()
        self._lifecycle_wakeup.set()
        if should_suspend:
            self._suspend_system_proxy()
        try:
            if should_disconnect:
                self.disconnect()
        finally:
            if shutdown_callback is not None:
                self._close_runtime()
                self.log("Browser page closed; stopping the application server and tunnel.")
                try:
                    shutdown_callback()
                except Exception as exc:
                    self.log("Could not request application shutdown: %s" % exc)
            elif should_disconnect:
                self.log("Browser page closed; active tunnel stopped.")
            elif should_suspend:
                self.log("Browser page closed; waiting through the reload grace period.")
            else:
                self.log("Browser page closed; waiting for the last active page.")
        return True

    def start_lifecycle(self, callback: Callable[[], None]) -> None:
        """Start the server-side fallback that handles lost close events."""
        with self.lock:
            self._shutdown_callback = callback
            if self._lifecycle_enabled:
                return
            self._lifecycle_enabled = True
            self._lifecycle_stop.clear()
            self._lifecycle_wakeup.clear()
        thread = threading.Thread(target=self._lifecycle_loop, name="arena-browser-lifecycle", daemon=True)
        self._lifecycle_thread = thread
        thread.start()

    def stop_lifecycle(self) -> None:
        with self.lock:
            self._lifecycle_enabled = False
            self._lifecycle_stop.set()
        self._lifecycle_wakeup.set()
        thread = self._lifecycle_thread
        if thread is not None and thread is not threading.current_thread():
            thread.join(timeout=3)

    def _lifecycle_loop(self) -> None:
        while not self._lifecycle_stop.is_set():
            try:
                self._expire_browser_sessions()
            except Exception as exc:  # keep the fallback alive after a bad callback/state
                self.log("Browser lifecycle error: %s" % exc)
            self._lifecycle_wakeup.wait(self.lifecycle_interval)
            self._lifecycle_wakeup.clear()

    def _expire_browser_sessions(self) -> None:
        """Expire silent pages and request shutdown after the last one closes.

        The callback is invoked outside the state lock.  Once shutdown has
        been committed, a new page cannot resurrect a server that is already
        stopping; before that commit, a reload simply cancels the close.
        """
        now = time.monotonic()
        callback: Optional[Callable[[], None]] = None
        with self.lock:
            if not self._browser_tracking or self._shutdown_requested:
                return
            has_closed = False
            for session in self.browser_sessions.values():
                status = session["status"]
                if status == "active" and now - session["last_seen"] >= self.session_timeout:
                    session["status"] = "closing"
                    session["close_at"] = now + self.close_grace
                    session["close_reason"] = "timeout"
                    status = "closing"
                if status == "closed":
                    has_closed = True
                elif status == "closing":
                    close_at = session["close_at"]
                    if close_at is None or now >= close_at:
                        session["status"] = "closed"
                        has_closed = True
            active = any(session["status"] == "active" for session in self.browser_sessions.values())
            pending = any(
                session["status"] == "closing"
                and session["close_at"] is not None
                and now < session["close_at"]
                for session in self.browser_sessions.values()
            )
            if active or pending:
                self._sync_browser_session_locked()
                self.browser_sessions = {
                    identifier: session for identifier, session in self.browser_sessions.items()
                    if session["status"] != "closed"
                }
                return
            if not has_closed:
                self._sync_browser_session_locked()
                return
            callback = self._commit_shutdown_locked()

        try:
            self.disconnect()
        finally:
            # disconnect() normally restores the token.  Also close the
            # manager directly so a stale/failed token cannot leave Windows
            # pointing at a bridge which is about to disappear.
            try:
                self.system_proxy.close()
            except Exception as exc:
                self.log("Could not restore system proxy during browser shutdown: %s" % exc)
            self._close_runtime()
            self.log("Last browser page closed; stopping the application server and tunnel.")
            if callback is not None:
                try:
                    callback()
                except Exception as exc:
                    self.log("Could not request application shutdown: %s" % exc)

    def _job(self, kind: str, message: str) -> str:
        identifier = uuid.uuid4().hex
        with self.lock:
            self.jobs[identifier] = {
                "id": identifier,
                "kind": kind,
                "status": "running",
                "message": message,
                # ``progress`` is null for work without a known unit of work;
                # the browser renders those jobs as an animated bar instead.
                "progress": None,
                "completed": 0,
                "total": None,
                "remaining": None,
                "current_server": "",
                "current_action": "",
                "active_tests": [],
            }
            # Keep the state response small if many tests were run in one session.
            if len(self.jobs) > 40:
                for old in list(self.jobs)[:-40]:
                    del self.jobs[old]
        return identifier

    def _set_job(
        self,
        identifier: str,
        status: str,
        message: str = "",
        error: str = "",
        completed: Optional[int] = None,
        total: Optional[int] = None,
        current_server: Optional[str] = None,
        current_action: Optional[str] = None,
        active_tests: Optional[List[Dict[str, str]]] = None,
    ) -> None:
        with self.lock:
            job = self.jobs.get(identifier)
            if job is not None:
                job.update({"status": status, "message": message, "error": error})
                if completed is not None:
                    job["completed"] = max(0, int(completed))
                if total is not None:
                    job["total"] = max(0, int(total))
                if current_server is not None:
                    job["current_server"] = current_server
                if current_action is not None:
                    job["current_action"] = current_action
                if active_tests is not None:
                    job["active_tests"] = [dict(item) for item in active_tests]
                if status != "running":
                    # A terminal job must not continue to advertise tests that
                    # are no longer running (including after an exception).
                    job["active_tests"] = []
                if job.get("total") is not None:
                    total_value = job["total"]
                    completed_value = job.get("completed", 0)
                    job["progress"] = (
                        100 if total_value == 0
                        else min(100, round(completed_value * 100 / total_value))
                    )
                    job["remaining"] = max(0, total_value - completed_value)
                else:
                    job["remaining"] = None

    def _start(self, kind: str, message: str, function) -> str:
        identifier = self._job(kind, message)

        def run() -> None:
            try:
                with use_runtime(self._runtime):
                    result = function(identifier)
            except Exception as exc:  # surfaced to the browser, not lost in a thread
                self._set_job(identifier, "error", str(exc), str(exc))
                self.log("Error (%s): %s" % (exc.__class__.__name__, exc))
            else:
                self._set_job(identifier, "done", "Completed")
                self.log("%s completed." % kind)
                if result is not None:
                    self._set_job(identifier, "done", str(result))

        threading.Thread(target=run, daemon=True).start()
        return identifier

    def _browser_names(self) -> List[str]:
        """Return browser names without blocking the state lock on a scan."""
        now = time.monotonic()
        with self._browser_cache_lock:
            if self._browser_names_cache_at and now - self._browser_names_cache_at < BROWSER_CACHE_SECONDS:
                return list(self._browser_names_cache)
            names = sorted({browser.name for browser in find_browsers()})
            self._browser_names_cache = names
            self._browser_names_cache_at = time.monotonic()
            return list(names)

    def snapshot(self) -> Dict[str, Any]:
        # Fetch this before taking the state lock: executable-path checks can
        # be slow and must not delay job updates or other API requests.
        browser_names = self._browser_names()
        with self.lock:
            self._prune_current()
            connection = self.current
            servers = [_server_dict(server) for server in self.store.all()]
            current = None
            if connection is not None:
                current = {
                    "id": connection.server.id,
                    "name": connection.server.name,
                    "proxy_url": connection.proxy_url,
                    "system_proxy": self._system_proxy_token is not None,
                    "system_proxy_error": self._system_proxy_error,
                    "target": self._connection_target,
                    "browser": self._connection_browser,
                }
            jobs = [dict(job) for job in self.jobs.values()]
            working_pings = [server["ping"] for server in servers if server["ping"] is not None]
            engine_ready = bool(self.xray._exe and self.xray._exe.is_file())
            result: Dict[str, Any] = {
                "servers": servers,
                "current": current,
                "settings": dict(self.settings.__dict__),
                "browsers": browser_names,
                "logs": list(self.logs)[-250:],
                "jobs": jobs,
                "engine": {"ready": engine_ready, "status": "ready" if engine_ready else "on-demand"},
                "counts": {
                    "total": len(servers),
                    "working": len(working_pings),
                    "last_ping": min(working_pings) if working_pings else None,
                },
                "traffic": {},
            }
        # Metrics and browser discovery are observational network/filesystem
        # operations; neither should hold the state lock while waiting.
        result["traffic"] = self._traffic_snapshot(connection)
        return result

    def add_text(self, text: str, own: bool = False) -> Dict[str, Any]:
        with self.lock:
            added, errors = self.store.add_text(text, own=_bool(own))
            self.log("Added %d link(s); %d invalid." % (len(added), len(errors)))
            result: Dict[str, Any] = {
                "added": len(added),
                "ids": [server.id for server in added],
                "errors": errors,
            }
        # snapshot() may perform a cached browser scan; do not hold the state
        # lock while that scan is in progress.
        result["state"] = self.snapshot()
        return result

    def refresh(self) -> Dict[str, Any]:
        """Reload saved lists and settings after an external file change."""
        with self.lock:
            self.store.load()
            self.store.load_settings()
            self.settings = self.store.settings
            self.xray.settings = self.settings
            self.log("Saved server list and settings reloaded.")
        return self.snapshot()

    def open_data_folder(self) -> str:
        """Open the folder containing the saved lists, without a shell."""
        path = self.store.base_dir
        path.mkdir(parents=True, exist_ok=True)
        if os.name == "nt":
            command = ["explorer.exe", str(path)]
        elif sys.platform == "darwin":
            command = ["open", str(path)]
        else:
            command = ["xdg-open", str(path)]
        kwargs: Dict[str, Any] = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
        if os.name == "nt":
            kwargs["creationflags"] = subprocess.CREATE_NO_WINDOW
        try:
            subprocess.Popen(command, **kwargs)  # type: ignore[arg-type]
        except OSError as exc:
            raise EngineError("Could not open the data folder: %s" % exc) from exc
        self.log("Opened data folder: %s" % path)
        return str(path)

    def import_url(self, url: str) -> str:
        if not url.startswith(("http://", "https://")):
            raise ValueError("Enter an HTTP(S) list URL.")

        def work(identifier: str) -> str:
            self._set_job(identifier, "running", "Downloading list…")
            raw = download_list_with_mirrors(
                url,
                timeout=30,
                max_bytes=5 * 1024 * 1024,
                attempts=2,
                opener=urlopen,
                headers={"User-Agent": "Arena-Proxy-Python/9.0"},
            )
            with self.lock:
                added, errors = self.store.add_text(raw.decode("utf-8", "replace"))
                self.log("Imported %d link(s); skipped %d invalid." % (len(added), len(errors)))
                if not added:
                    detail = "; ".join(errors) or "No supported links were found in the downloaded list."
                    raise ValueError(detail)
                if errors:
                    job = self.jobs.get(identifier)
                    if job is not None:
                        job["warning"] = "%d invalid list entr%s skipped." % (
                            len(errors), "y" if len(errors) == 1 else "ies"
                        )
            return "%d server(s) imported; %d skipped." % (len(added), len(errors))

        return self._start("import", "Downloading list…", work)

    def discover(self) -> str:
        """Find supported servers from the legacy fresh-list sources."""
        with self.lock:
            if self._browser_tracking and not self.browser_session_active:
                raise EngineError("The browser page is closed; reload the page before searching.")
            if any(job["kind"] == "discover" and job["status"] == "running" for job in self.jobs.values()):
                raise EngineError("A server search is already running.")

        def work(job_id: str) -> str:
            def progress(completed: int, total: int) -> None:
                self._set_job(
                    job_id,
                    "running",
                    "Downloaded %d of %d lists…" % (completed, total),
                    completed=completed,
                    total=total,
                )

            result = discover_servers(progress=progress)
            if not self.browser_session_active:
                raise EngineError("The browser page was closed; discovery was stopped.")
            if not result.servers:
                detail = "; ".join(result.errors[:3]) or "No supported servers were found in the lists."
                raise ValueError(detail)
            with self.lock:
                existing = set(self.store.servers)
                for server in result.servers:
                    self.store.add_server(server, save=False)
                self.store.save()
                added = sum(1 for server in result.servers if server.url not in existing)
                warnings = []
                if result.errors:
                    warnings.append("%d list(s) could not be downloaded" % len(result.errors))
                if result.skipped:
                    warnings.append("%d unsupported or invalid entr%s skipped" % (
                        result.skipped, "y" if result.skipped == 1 else "ies"
                    ))
                if result.truncated:
                    warnings.append("the result was limited to %d servers" % len(result.servers))
                if warnings:
                    job = self.jobs.get(job_id)
                    if job is not None:
                        job["warning"] = "; ".join(warnings)
                self.log("Discovered %d server(s); %d new; %d list error(s)." % (
                    len(result.servers), added, len(result.errors)
                ))
                return "%d server(s) discovered; %d new." % (len(result.servers), added)

        return self._start("discover", "Searching for servers…", work)

    def remove(self, identifier: str) -> None:
        with self.lock:
            server = self._find(identifier)
            if server is None:
                raise ValueError("Server not found.")
            if self.current is not None and self.current.server.url == server.url:
                current = self.current
                token = self._system_proxy_token
                self._remember_traffic(current)
                self.current = None
                try:
                    current.close()
                finally:
                    self._runtime.unregister(current)
                    self._restore_system_proxy(token)
                self._system_proxy_error = None
            self.store.remove(server.url)
            self.log("Removed %s." % server.name)

    def update_settings(self, data: Dict[str, Any]) -> None:
        allowed = set(Settings().__dataclass_fields__)
        if "ui_mode" in data:
            mode = str(data.get("ui_mode") or "").strip().lower()
            if mode not in {"simple", "advanced"}:
                raise ValueError("UI mode must be 'simple' or 'advanced'.")
            data = dict(data)
            data["ui_mode"] = mode
        with self.lock:
            for key, value in data.items():
                if key in allowed:
                    setattr(self.settings, key, value)
            self.settings.normalized()
            self.store.save_settings()
            self.xray.settings = self.settings
            self.log("Settings saved.")

    def check_xray(self, path: str) -> str:
        """Validate a user-supplied executable path without starting a tunnel."""
        candidate = Path(str(path or "")).expanduser()
        if not candidate.is_file():
            raise EngineError("The Xray executable was not found at this path.")
        if not self.xray._version_ok(candidate):
            raise EngineError("The file at this path could not be run as Xray.")
        self.log("Xray executable path checked: %s" % candidate)
        return str(candidate)

    def _apply_result(self, server: Server, result: TestResult) -> None:
        with self.lock:
            self.store.mark_result(server, result.ping_ms, result.ok, result.message)
            self.log("%s: %s" % (server.name, result.message or ("working" if result.ok else "failed")))

    def test(self, identifier: Optional[str] = None, all_servers: bool = False) -> str:
        with self.lock:
            if all_servers:
                servers = [
                    server
                    for server in self.store.all()
                    if (server.kind == "xray" and self.settings.scan_v2ray)
                    or (server.kind != "xray" and self.settings.scan_classic)
                ]
                servers.sort(key=lambda server: (0 if server.kind == "xray" else 1, server.ping, server.url))
            elif identifier:
                server = self._find(identifier)
                if server is None:
                    raise ValueError("Server not found.")
                servers = [server]
            else:
                raise ValueError("Select a server first.")
        if not servers:
            raise ValueError("No servers match the enabled scan types.")

        def work(job_id: str) -> str:
            total = len(servers)
            active: Dict[str, Dict[str, str]] = {}
            finished_ids = set()
            completed = 0

            def update(server: Server, stage: Optional[str] = None, done: bool = False) -> None:
                """Publish both the active test and the aggregate counters."""
                nonlocal completed
                with self.lock:
                    if done:
                        if server.id in finished_ids:
                            return
                        finished_ids.add(server.id)
                        active.pop(server.id, None)
                        completed += 1
                    elif server.id in finished_ids:
                        # A late callback must not resurrect a finished test.
                        return
                    elif stage:
                        # Moving an existing entry to the end makes the most
                        # recently updated test the primary status message.
                        active.pop(server.id, None)
                        active[server.id] = {
                            "id": server.id,
                            "name": server.name,
                            "stage": stage,
                        }
                    current = list(active.values())[-1] if active else None
                    remaining = max(0, total - completed)
                    if current is not None:
                        message = "Testing %s (%s); %d of %d complete, %d remaining" % (
                            current["name"], current["stage"], completed, total, remaining,
                        )
                    else:
                        message = "Testing server batch; %d of %d complete, %d remaining" % (
                            completed, total, remaining,
                        )
                    self._set_job(
                        job_id,
                        "running",
                        message,
                        completed=completed,
                        total=total,
                        current_server=current["name"] if current else server.name,
                        current_action=current["stage"] if current else "",
                        active_tests=list(active.values()),
                    )

            def run_one(server: Server) -> TestResult:
                update(server, "connecting")
                with use_runtime(self._runtime):
                    with capture(self.log):
                        return test_server(
                            server,
                            self.settings,
                            self.xray,
                            lambda stage: update(server, stage),
                        )

            initial_active = []
            if len(servers) == 1:
                initial_active = [{
                    "id": servers[0].id,
                    "name": servers[0].name,
                    "stage": "connecting",
                }]
            self._set_job(
                job_id,
                "running",
                "Testing %d server(s)…" % total,
                completed=0,
                total=total,
                current_server=servers[0].name if len(servers) == 1 else "",
                current_action="connecting" if len(servers) == 1 else "",
                active_tests=initial_active,
            )

            if len(servers) == 1:
                server = servers[0]
                result = run_one(server)
                self._apply_result(server, result)
                update(server, done=True)
                return result.message or ("Working" if result.ok else "Failed")

            from concurrent.futures import ThreadPoolExecutor, as_completed

            with ThreadPoolExecutor(max_workers=self.settings.workers) as pool:
                futures = {pool.submit(run_one, server): server for server in servers}
                for future in as_completed(futures):
                    server = futures[future]
                    try:
                        result = future.result()
                    except Exception as exc:
                        result = TestResult(False, message=str(exc))
                    self._apply_result(server, result)
                    update(server, done=True)
            return "%d server(s) tested." % total

        return self._start("test", "Testing %d server(s)…" % len(servers), work)

    def _activate_system_for_connection(
        self, connection: ProxyConnection, previous: Optional[ProxyConnection]
    ) -> Tuple[Optional[int], str]:
        """Activate the OS proxy while preserving legacy switch semantics."""

        try:
            token = self.system_proxy.activate(connection.proxy_url)
        except SystemProxyUnavailable as exc:
            if previous is not None and self._system_proxy_token is not None:
                raise EngineError("Could not configure system proxy: %s" % exc) from exc
            try:
                self.system_proxy.close()
            except Exception as cleanup_exc:
                self.log("Could not clean up system proxy after unavailable backend: %s" % cleanup_exc)
            warning = (
                "System proxy unavailable: %s. The local tunnel is active; "
                "the browser was not opened." % exc
            )
            self._system_proxy_error = warning
            self.log(warning)
            return None, warning
        except Exception as exc:
            if previous is None:
                try:
                    self.system_proxy.close()
                except Exception as cleanup_exc:
                    self.log("Could not restore system proxy after a failed connection: %s" % cleanup_exc)
            if isinstance(exc, EngineError):
                raise
            raise EngineError("Could not configure system proxy: %s" % exc) from exc
        self._system_proxy_error = None
        return token, ""

    def connect(
        self,
        identifier: str,
        open_browser: Optional[bool] = None,
        session_id: str = "",
        target: Optional[str] = None,
        browser: Optional[str] = None,
    ) -> str:
        if target is None:
            # Old API callers retain their original system-proxy/auto-connect
            # behavior.  The new UI always sends an explicit destination.
            connection_target = "legacy"
        else:
            connection_target = str(target).strip().lower()
            if connection_target not in {"browser", "system", "both"}:
                raise ValueError("Connection target must be browser, system or both")
        use_system_proxy = connection_target != "browser"
        if connection_target == "legacy":
            should_open_browser = self.settings.auto_connect or bool(open_browser)
            active_target = "both" if should_open_browser else "system"
        else:
            # Browser/both explicitly request a browser.  System mode keeps
            # the saved auto-connect/request flag, but any resulting browser
            # opening still requires an explicit browser choice below.
            should_open_browser = connection_target in {"browser", "both"} or (
                connection_target == "system"
                and (self.settings.auto_connect or bool(open_browser))
            )
            active_target = connection_target
        if connection_target != "legacy" and should_open_browser:
            # The explicit UI flow must not silently choose the saved/first
            # browser.  Old API calls (target omitted) keep their legacy behavior.
            browser_name = str(browser or "").strip()
            if not browser_name or browser_name.lower() == "auto":
                raise ValueError("Choose a browser before opening a browser connection")
        else:
            browser_name = str(browser or self.settings.browser or "auto").strip()

        with self.lock:
            self._prune_current()
            generation = self._connection_generation
            if self._shutdown_requested or not self.browser_session_active:
                raise EngineError("The browser page is closed; reload the page before connecting.")
            if session_id and not self.session_is_active(session_id):
                raise EngineError("This browser session is no longer active.")
            server = self._find(identifier)
            if server is None:
                raise ValueError("Server not found.")

        def work(_job_id: str) -> str:
            self.log(
                "Connect requested: %s; target=%s; browser=%s"
                % (server.display_address, active_target, browser_name)
            )
            with capture(self.log):
                connection = connect_server(server, self.settings, self.xray)
            proxy_warning = ""
            with self.lock:
                if (
                    generation != self._connection_generation
                    or self._shutdown_requested
                    or not self.browser_session_active
                    or (session_id and not self.session_is_active(session_id))
                ):
                    connection.close()
                    raise EngineError("The browser page was closed before the connection finished.")
                previous = self.current
                previous_token = self._system_proxy_token
                proxy_token: Optional[int] = None
                try:
                    if use_system_proxy:
                        proxy_token, proxy_warning = self._activate_system_for_connection(
                            connection, previous
                        )
                    elif previous_token is not None:
                        # Switching from Windows/system mode to browser-only
                        # mode must not leave the OS proxy pointed at the old
                        # tunnel after the new connection is installed.
                        if not self._restore_system_proxy(previous_token):
                            raise EngineError("Could not restore the previous system proxy")
                        if self._system_proxy_token == previous_token:
                            self._system_proxy_token = None
                    if not use_system_proxy:
                        self._system_proxy_error = None
                except Exception:
                    connection.close()
                    raise
                self.current = connection
                self._system_proxy_token = proxy_token
                self._system_proxy_suspended = False
                self._connection_target = active_target
                self._connection_browser = browser_name if should_open_browser else ""
                if proxy_token is not None:
                    self.log("System proxy enabled through the local HTTP bridge.")
                if previous is not None and previous is not connection:
                    self._remember_traffic(previous)
                    try:
                        previous.close()
                    finally:
                        self._runtime.unregister(previous)
                self.log(
                    "Connected: %s at %s; target=%s"
                    % (server.name, connection.proxy_url, active_target)
                )
            # A browser failure must not discard an otherwise working tunnel.
            # Legacy callers keep the original no-argument open_browser call.
            browser_error = ""
            if should_open_browser:
                try:
                    if connection_target == "legacy":
                        self.open_browser()
                    else:
                        self.open_browser(browser_name)
                except (EngineError, OSError, ValueError) as exc:
                    browser_error = str(exc)
                    self.log("Browser error after connection: %s" % exc)
            warning = proxy_warning
            if browser_error:
                warning = (warning + " " if warning else "") + browser_error
            if warning:
                with self.lock:
                    job = self.jobs.get(_job_id)
                    if job is not None:
                        job["warning"] = warning
            message = "%s connected at %s" % (server.name, connection.proxy_url)
            if warning:
                message += " (warning: %s)" % warning
            return message

        return self._start("connect", "Connecting to %s…" % server.display_address, work)

    def open_browser(self, browser_name: Optional[str] = None) -> None:
        with self.lock:
            self._prune_current()
            if self.current is None:
                raise EngineError("Connect a server first.")
            connection = self.current
            settings = self.settings
            target = self._connection_target
        browsers = find_browsers()
        if not browsers:
            raise EngineError("No supported browser was found. Install Chrome, Edge, Brave or Firefox.")
        requested = str(browser_name if browser_name is not None else settings.browser or "auto")
        chosen = next((item for item in browsers if item.name == requested), None)
        if chosen is None:
            if browser_name is not None and requested not in {"", "auto"}:
                raise EngineError("The selected browser is not available: %s" % requested)
            chosen = browsers[0]
        profile = app_data_dir() / ("browser-" + chosen.name.lower().replace(" ", "-"))
        use_system_proxy = target != "browser"
        with self.lock:
            self._prune_current()
            if (
                self._shutdown_requested
                or self.current is not connection
                or not getattr(connection, "is_alive", True)
            ):
                raise EngineError("The active connection changed; connect again before opening a browser.")
            if use_system_proxy:
                if self._system_proxy_token is None:
                    try:
                        self._system_proxy_token = self.system_proxy.activate(connection.proxy_url)
                        self._system_proxy_error = None
                    except SystemProxyUnavailable as exc:
                        self._system_proxy_error = "System proxy unavailable: %s" % exc
                        raise
                    except Exception as exc:
                        self._system_proxy_error = str(exc)
                        if isinstance(exc, EngineError):
                            raise
                        raise EngineError("Could not configure system proxy: %s" % exc) from exc
                proxy_url = connection.proxy_url
            else:
                # Browser-only mode uses a loopback HTTP CONNECT bridge owned
                # by ProxyConnection; it never changes the Windows/GNOME proxy.
                proxy_url = connection.browser_proxy_url()
        self._system_proxy_suspended = False
        if use_system_proxy:
            # Keep the original call shape for integrations which mock or wrap
            # launch_browser; browser-only mode opts into the new argument.
            launch_browser(chosen, proxy_url, settings.target_url, profile)
        else:
            launch_browser(
                chosen, proxy_url, settings.target_url, profile, browser_proxy=True
            )
        self.log(
            "Opened %s with the %s."
            % (chosen.name, "active system proxy" if use_system_proxy else "browser-only proxy")
        )

    def disconnect(self) -> None:
        with self.lock:
            # Invalidate any connect worker which has not activated its tunnel
            # yet.  It will close that connection instead of resurrecting it.
            self._connection_generation += 1
            current = self.current
            token = self._system_proxy_token
            self.current = None
            try:
                if current is not None:
                    self._remember_traffic(current)
                    try:
                        current.close()
                    finally:
                        self._runtime.unregister(current)
            finally:
                restored = self._restore_system_proxy(token)
                try:
                    # restore(token) is a no-op for a stale token.  close()
                    # restores the manager's saved snapshot regardless and is
                    # also a second chance after a transient backend failure.
                    self.system_proxy.close()
                except Exception as exc:
                    restored = False
                    self.log("Could not restore system proxy during disconnect: %s" % exc)
                else:
                    if self._system_proxy_token is not None:
                        self._system_proxy_token = None
                    restored = True
            self._system_proxy_error = None
            if restored:
                self._system_proxy_suspended = False
            self._connection_target = "system"
            self._connection_browser = ""
            self.log(
                "Tunnel stopped; system proxy settings restored."
                if restored
                else "Tunnel stopped; system proxy restoration will be retried."
            )

    def clear_logs(self) -> None:
        with self.lock:
            self.logs.clear()

    def logs_text(self) -> str:
        with self.lock:
            return "\n".join(self.logs)

    def open_legacy(self) -> None:
        legacy = _program_dir() / "My-Proxy-v8.8.bat"
        if not legacy.is_file():
            raise EngineError("The legacy BAT file was not found.")
        if os.name == "nt":
            subprocess.Popen(["cmd", "/c", "start", "", str(legacy)])
        else:
            raise EngineError("The legacy version is a Windows BAT file: %s" % legacy)

    def _close_runtime(self) -> None:
        try:
            self._runtime.close_all()
        except Exception as exc:
            self.log("Could not close runtime tunnels during shutdown: %s" % exc)

    def close(self) -> None:
        with self.lock:
            self._shutdown_requested = True
            self.browser_session_active = False
        self.stop_lifecycle()
        try:
            try:
                self.disconnect()
            except Exception as exc:
                self.log("Could not disconnect cleanly: %s" % exc)
        finally:
            self._close_runtime()
            try:
                # This is a second restoration attempt after a transient backend
                # failure; disconnect() deliberately keeps the token for retry.
                self.system_proxy.close()
            except Exception as exc:
                self.log("Could not restore system proxy during shutdown: %s" % exc)


class WebApplication:
    def __init__(
        self,
        host: str = "127.0.0.1",
        port: int = 0,
        base_dir: Optional[Path] = None,
        browser_lifecycle: bool = False,
        session_timeout: float = BROWSER_SESSION_TIMEOUT,
        close_grace: float = BROWSER_CLOSE_GRACE,
        system_proxy: Optional[SystemProxyManager] = None,
    ):
        self.state = WebState(
            base_dir=base_dir,
            session_timeout=session_timeout,
            close_grace=close_grace,
            system_proxy=system_proxy,
        )
        self.httpd = ThreadingHTTPServer((host, port), WebRequestHandler)
        self.httpd.daemon_threads = True
        self.httpd.state = self.state  # type: ignore[attr-defined]
        self.host = host
        self.port = int(self.httpd.server_address[1])
        self._serving = threading.Event()
        self._stop_request_lock = threading.Lock()
        self._server_close_lock = threading.Lock()
        self._state_close_lock = threading.Lock()
        self._state_closed = False
        self._stop_requested = False
        self._server_closed = False
        self._stop_thread: Optional[threading.Thread] = None
        # Embedders and API-only tests can opt out.  The normal My-Proxy.py
        # launcher enables it so closing the last page stops the whole app.
        if browser_lifecycle:
            self.state.start_lifecycle(self.request_stop)

    @property
    def local_url(self) -> str:
        return "http://127.0.0.1:%d" % self.port

    def serve_forever(self) -> None:
        self._serving.set()
        try:
            self.httpd.serve_forever()
        finally:
            self._serving.clear()

    def request_stop(self) -> None:
        """Request an idempotent shutdown from the lifecycle thread."""
        with self._stop_request_lock:
            if self._stop_requested:
                return
            self._stop_requested = True
            thread = threading.Thread(target=self._stop_http, name="arena-http-shutdown", daemon=True)
            self._stop_thread = thread
        # HTTPServer.shutdown() must not be called by the serve_forever thread.
        thread.start()

    def _close_state(self) -> None:
        with self._state_close_lock:
            if self._state_closed:
                return
            self._state_closed = True
        self.state.close()

    def _stop_http(self) -> None:
        with self._server_close_lock:
            if self._server_closed:
                return
            try:
                if self._serving.is_set():
                    self.httpd.shutdown()
            finally:
                try:
                    self.httpd.server_close()
                finally:
                    try:
                        # Stopping the HTTP socket is also a full application
                        # shutdown: close every active and starting tunnel.
                        self._close_state()
                    finally:
                        self._server_closed = True

    def close(self) -> None:
        try:
            self._close_state()
        finally:
            self.request_stop()
            thread = self._stop_thread
            if thread is not None and thread is not threading.current_thread():
                thread.join(timeout=5)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Arena Proxy Python web interface")
    parser.add_argument("--host", default="127.0.0.1", help="listen address (default: loopback)")
    parser.add_argument("--port", type=int, default=0, help="listen port (default: automatic)")
    parser.add_argument("--no-browser", action="store_true", help="do not open the local browser window")
    parser.add_argument("--no-discover", action="store_true", help="do not automatically search public lists at startup")
    parser.add_argument(
        "--no-browser-lifecycle",
        action="store_true",
        help="keep the HTTP server running after the last browser page closes (for previews/API use)",
    )
    parser.add_argument("--data-dir", type=Path, default=None, help="server list directory")
    args = parser.parse_args(argv)
    app = WebApplication(
        args.host,
        args.port,
        args.data_dir,
        browser_lifecycle=not args.no_browser_lifecycle,
    )
    print("Arena Proxy is running at %s" % app.local_url, flush=True)
    print("Press Ctrl+C to stop. Closing the last browser page stops the server and tunnel.", flush=True)
    if not args.no_browser:
        threading.Timer(0.4, lambda: webbrowser.open(app.local_url)).start()
    if not args.no_discover and app.state.settings.auto_discover:
        def start_discovery() -> None:
            try:
                app.state.discover()
            except Exception as exc:
                app.state.log("Automatic discovery could not start: %s" % exc)

        timer = threading.Timer(1.0, start_discovery)
        timer.daemon = True
        timer.start()
    try:
        app.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        app.close()
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
