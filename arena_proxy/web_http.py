"""HTTP routing and static-file serving for the local web interface."""

from __future__ import annotations

import json
from http.server import BaseHTTPRequestHandler
from pathlib import Path
from typing import TYPE_CHECKING, Any, Dict, Optional
from urllib.parse import unquote, urlsplit

from .net import EngineError

if TYPE_CHECKING:
    from .web import WebState


STATIC_DIR = Path(__file__).resolve().parent / "static"


def _bool(value: Any) -> bool:
    return value is True or str(value).lower() in {"1", "true", "yes", "on"}


class WebRequestHandler(BaseHTTPRequestHandler):
    server_version = "ArenaProxy/9.0"

    @property
    def state(self) -> WebState:
        return self.server.state  # type: ignore[attr-defined]

    def log_message(self, _format: str, *args: Any) -> None:
        # The in-app activity log is more useful than a noisy console.
        return

    def _send(
        self,
        status: int,
        body: bytes,
        content_type: str = "application/json; charset=utf-8",
        extra_headers: Optional[Dict[str, str]] = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for key, value in (extra_headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        self.wfile.write(body)

    def _json(self, value: Any, status: int = 200) -> None:
        self._send(status, json.dumps(value, ensure_ascii=False).encode("utf-8"))

    def _error(self, message: str, status: int = 400) -> None:
        self._json({"error": message}, status)

    def _read_json(self) -> Dict[str, Any]:
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError as exc:
            raise ValueError("Invalid Content-Length") from exc
        if length <= 0 or length > 1024 * 1024:
            raise ValueError("Invalid request size")
        value = json.loads(self.rfile.read(length).decode("utf-8"))
        if not isinstance(value, dict):
            raise ValueError("Expected a JSON object")
        return value

    def do_GET(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        path = urlsplit(self.path).path
        try:
            if path == "/api/health":
                self._json({"ok": True})
            elif path == "/api/logs/export":
                body = (self.state.logs_text() + "\n").encode("utf-8")
                self._send(
                    200,
                    body,
                    "text/plain; charset=utf-8",
                    {"Content-Disposition": 'attachment; filename="arena-proxy.log"'},
                )
            elif path == "/api/state":
                self._json(self.state.snapshot())
            elif path.startswith("/api/jobs/"):
                identifier = path.rsplit("/", 1)[-1]
                with self.state.lock:
                    job = self.state.jobs.get(identifier)
                    if job is None:
                        self._error("Job not found", 404)
                    else:
                        self._json(job)
            elif path == "/" or path == "/index.html":
                self._static("index.html")
            elif path.startswith("/static/"):
                self._static(unquote(path[len("/static/") :]))
            elif path == "/favicon.ico":
                self._send(204, b"", "image/x-icon")
            else:
                self._error("Not found", 404)
        except Exception as exc:
            self._error(str(exc), 500)

    def do_POST(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        path = urlsplit(self.path).path
        try:
            data = self._read_json()
            if path == "/api/session/open":
                self._json({"ok": True, "session_id": self.state.open_session(str(data.get("session_id", "")))})
            elif path == "/api/session/heartbeat":
                active = self.state.heartbeat_session(str(data.get("session_id", "")))
                self._json({"ok": True, "active": active})
            elif path == "/api/session/close":
                closed = self.state.close_session(
                    str(data.get("session_id", "")), graceful=_bool(data.get("graceful", False))
                )
                self._json({"ok": True, "closed": closed})
            elif path == "/api/servers/discover":
                self._json({"job": self.state.discover()})
            elif path == "/api/servers/add":
                self._json(self.state.add_text(str(data.get("text", "")), _bool(data.get("own", False))))
            elif path == "/api/servers/import":
                self._json({"job": self.state.import_url(str(data.get("url", "")).strip())})
            elif path == "/api/servers/refresh":
                self._json({"ok": True, "state": self.state.refresh()})
            elif path == "/api/servers/remove":
                self.state.remove(str(data.get("id", "")))
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/servers/test":
                self._json({"job": self.state.test(data.get("id"), _bool(data.get("all", False)))})
            elif path == "/api/connect":
                requested_browser = data.get("open_browser")
                open_browser = None if requested_browser is None else _bool(requested_browser)
                session_id = str(data.get("session_id", "") or "")
                target = data.get("target")
                browser_name = data.get("browser_name")
                if target is not None and not isinstance(target, str):
                    raise ValueError("target must be browser, system or both")
                if browser_name is not None and not isinstance(browser_name, str):
                    raise ValueError("browser_name must be a string")
                identifier = str(data.get("id", ""))
                if target is None and browser_name is None:
                    # Preserve the original positional call for older clients
                    # and integrations which wrap WebState.connect.
                    job = self.state.connect(identifier, open_browser, session_id)
                else:
                    job = self.state.connect(
                        identifier, open_browser, session_id, target, browser_name
                    )
                self._json({"job": job})
            elif path == "/api/disconnect":
                self.state.disconnect()
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/browser":
                browser_name = data.get("browser_name")
                if browser_name is None or browser_name == "":
                    self.state.open_browser()
                else:
                    if not isinstance(browser_name, str):
                        raise ValueError("browser_name must be a string")
                    self.state.open_browser(browser_name)
                self._json({"ok": True})
            elif path == "/api/data-folder":
                self._json({"ok": True, "path": self.state.open_data_folder()})
            elif path == "/api/xray/check":
                checked = self.state.check_xray(str(data.get("path", "")))
                self._json({"ok": True, "path": checked, "message": "Xray executable is ready."})
            elif path == "/api/settings":
                self.state.update_settings(data)
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/logs/clear":
                self.state.clear_logs()
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/legacy":
                self.state.open_legacy()
                self._json({"ok": True})
            else:
                self._error("Not found", 404)
        except (ValueError, EngineError, OSError) as exc:
            self._error(str(exc), 400)
        except Exception as exc:
            self._error(str(exc), 500)

    def _static(self, relative: str) -> None:
        if relative in {"", "index.html"}:
            relative = "index.html"
        candidate = (STATIC_DIR / relative).resolve()
        try:
            candidate.relative_to(STATIC_DIR.resolve())
        except ValueError:
            self._error("Not found", 404)
            return
        if not candidate.is_file():
            self._error("Not found", 404)
            return
        content_types = {
            ".html": "text/html; charset=utf-8",
            ".css": "text/css; charset=utf-8",
            ".js": "application/javascript; charset=utf-8",
            ".woff2": "font/woff2",
            ".ttf": "font/ttf",
            ".txt": "text/plain; charset=utf-8",
            ".svg": "image/svg+xml",
            ".png": "image/png",
            ".ico": "image/x-icon",
        }
        self._send(200, candidate.read_bytes(), content_types.get(candidate.suffix, "application/octet-stream"))
