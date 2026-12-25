"""Small standard-library web front end for the Python proxy manager.

The browser talks only to relative ``/api`` URLs on this same server.  The
server is loopback-only by default; the preview launcher can explicitly select
``0.0.0.0`` when a remote preview is needed.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import threading
import uuid
import webbrowser
from collections import deque
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Dict, List, Optional
from urllib.parse import unquote, urlsplit
from urllib.request import Request, urlopen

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
from .store import ServerStore, app_data_dir


STATIC_DIR = Path(__file__).resolve().parent / "static"


def _program_dir() -> Path:
    candidate = Path(__file__).resolve().parent.parent
    try:
        candidate.mkdir(parents=True, exist_ok=True)
        probe = candidate / ".arena-write-test"
        probe.write_text("ok", encoding="ascii")
        probe.unlink()
        return candidate
    except OSError:
        return app_data_dir()


def _bool(value: Any) -> bool:
    return value is True or str(value).lower() in {"1", "true", "yes", "on"}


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

    def __init__(self, base_dir: Optional[Path] = None, settings_path: Optional[Path] = None):
        if settings_path is None and base_dir is not None:
            settings_path = Path(base_dir) / "settings.json"
        self.store = ServerStore(base_dir or _program_dir(), settings_path)
        self.settings: Settings = self.store.settings
        self.lock = threading.RLock()
        self.current: Optional[ProxyConnection] = None
        self.logs = deque(maxlen=600)
        self.jobs: Dict[str, Dict[str, Any]] = {}
        xray_dir = (Path(base_dir) / "xray") if base_dir is not None else (app_data_dir() / "xray")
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

    def _job(self, kind: str, message: str) -> str:
        identifier = uuid.uuid4().hex
        with self.lock:
            self.jobs[identifier] = {"id": identifier, "kind": kind, "status": "running", "message": message}
            # Keep the state response small if many tests were run in one session.
            if len(self.jobs) > 40:
                for old in list(self.jobs)[:-40]:
                    del self.jobs[old]
        return identifier

    def _set_job(self, identifier: str, status: str, message: str = "", error: str = "") -> None:
        with self.lock:
            job = self.jobs.get(identifier)
            if job is not None:
                job.update({"status": status, "message": message, "error": error})

    def _start(self, kind: str, message: str, function) -> str:
        identifier = self._job(kind, message)

        def run() -> None:
            try:
                result = function(identifier)
            except Exception as exc:  # surfaced to the browser, not lost in a thread
                self._set_job(identifier, "error", str(exc), str(exc))
                self.log("Error: %s" % exc)
            else:
                self._set_job(identifier, "done", "Completed")
                self.log("%s completed." % kind)
                if result is not None:
                    self._set_job(identifier, "done", str(result))

        threading.Thread(target=run, daemon=True).start()
        return identifier

    def snapshot(self) -> Dict[str, Any]:
        with self.lock:
            servers = [_server_dict(server) for server in self.store.all()]
            current = None
            if self.current is not None:
                current = {
                    "id": self.current.server.id,
                    "name": self.current.server.name,
                    "proxy_url": self.current.proxy_url,
                }
            jobs = [dict(job) for job in self.jobs.values()]
            return {
                "servers": servers,
                "current": current,
                "settings": dict(self.settings.__dict__),
                "browsers": sorted({browser.name for browser in find_browsers()}),
                "logs": list(self.logs)[-250:],
                "jobs": jobs,
                "counts": {
                    "total": len(servers),
                    "working": sum(1 for server in servers if server["ping"] is not None),
                },
            }

    def add_text(self, text: str, own: bool = False) -> Dict[str, Any]:
        with self.lock:
            added, errors = self.store.add_text(text, own=bool(own))
            self.log("Added %d link(s); %d invalid." % (len(added), len(errors)))
            return {"added": len(added), "errors": errors, "state": self.snapshot()}

    def import_url(self, url: str) -> str:
        if not url.startswith(("http://", "https://")):
            raise ValueError("Enter an HTTP(S) list URL.")

        def work(identifier: str) -> str:
            self._set_job(identifier, "running", "Downloading list…")
            request = Request(url, headers={"User-Agent": "Arena-Proxy-Python/9.0"})
            with urlopen(request, timeout=30) as response:
                raw = response.read(5 * 1024 * 1024)
            with self.lock:
                added, errors = self.store.add_text(raw.decode("utf-8", "replace"))
                self.log("Imported %d link(s); skipped %d invalid." % (len(added), len(errors)))
            return "%d server(s) imported; %d skipped." % (len(added), len(errors))

        return self._start("import", "Downloading list…", work)

    def remove(self, identifier: str) -> None:
        with self.lock:
            server = self._find(identifier)
            if server is None:
                raise ValueError("Server not found.")
            if self.current is not None and self.current.server.url == server.url:
                self.current.close()
                self.current = None
            self.store.remove(server.url)
            self.log("Removed %s." % server.name)

    def update_settings(self, data: Dict[str, Any]) -> None:
        allowed = set(Settings().__dataclass_fields__)
        with self.lock:
            for key, value in data.items():
                if key in allowed:
                    setattr(self.settings, key, value)
            self.settings.normalized()
            self.store.save_settings()
            self.xray.settings = self.settings
            self.log("Settings saved.")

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
            if len(servers) == 1:
                result = test_server(servers[0], self.settings, self.xray)
                self._apply_result(servers[0], result)
                return result.message or ("Working" if result.ok else "Failed")
            from concurrent.futures import ThreadPoolExecutor, as_completed

            completed = 0
            with ThreadPoolExecutor(max_workers=self.settings.workers) as pool:
                futures = {pool.submit(test_server, server, self.settings, self.xray): server for server in servers}
                for future in as_completed(futures):
                    server = futures[future]
                    try:
                        result = future.result()
                    except Exception as exc:
                        result = TestResult(False, message=str(exc))
                    self._apply_result(server, result)
                    completed += 1
                    self._set_job(job_id, "running", "Tested %d of %d" % (completed, len(servers)))
            return "%d server(s) tested." % len(servers)

        return self._start("test", "Testing %d server(s)…" % len(servers), work)

    def connect(self, identifier: str, open_browser: bool = False) -> str:
        with self.lock:
            server = self._find(identifier)
            if server is None:
                raise ValueError("Server not found.")

        def work(_job_id: str) -> str:
            connection = connect_server(server, self.settings, self.xray)
            with self.lock:
                if self.current is not None and self.current is not connection:
                    self.current.close()
                self.current = connection
                self.log("Connected: %s at %s" % (server.name, connection.proxy_url))
            if open_browser:
                self.open_browser()
            return "%s connected at %s" % (server.name, connection.proxy_url)

        return self._start("connect", "Connecting to %s…" % server.display_address, work)

    def open_browser(self) -> None:
        with self.lock:
            if self.current is None:
                raise EngineError("Connect a server first.")
            connection = self.current
            settings = self.settings
        browsers = find_browsers()
        if not browsers:
            raise EngineError("No supported browser was found. Install Chrome, Edge, Brave or Firefox.")
        chosen = next((browser for browser in browsers if browser.name == settings.browser), browsers[0])
        profile = app_data_dir() / ("browser-" + chosen.name.lower().replace(" ", "-"))
        launch_browser(chosen, connection.proxy_url, settings.target_url, profile)
        self.log("Opened %s with the active local tunnel." % chosen.name)

    def disconnect(self) -> None:
        with self.lock:
            if self.current is not None:
                self.current.close()
                self.current = None
            self.log("Tunnel stopped; system proxy settings were not changed.")

    def clear_logs(self) -> None:
        with self.lock:
            self.logs.clear()

    def open_legacy(self) -> None:
        legacy = _program_dir() / "My-Proxy-v8.8.bat"
        if not legacy.is_file():
            raise EngineError("The legacy BAT file was not found.")
        if os.name == "nt":
            subprocess.Popen(["cmd", "/c", "start", "", str(legacy)])
        else:
            raise EngineError("The legacy version is a Windows BAT file: %s" % legacy)

    def close(self) -> None:
        self.disconnect()


class WebRequestHandler(BaseHTTPRequestHandler):
    server_version = "ArenaProxy/9.0"

    @property
    def state(self) -> WebState:
        return self.server.state  # type: ignore[attr-defined]

    def log_message(self, _format: str, *args: Any) -> None:
        # The in-app activity log is more useful than a noisy console.
        return

    def _send(self, status: int, body: bytes, content_type: str = "application/json; charset=utf-8") -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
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
            if path == "/api/servers/add":
                self._json(self.state.add_text(str(data.get("text", "")), _bool(data.get("own", False))))
            elif path == "/api/servers/import":
                self._json({"job": self.state.import_url(str(data.get("url", "")).strip())})
            elif path == "/api/servers/remove":
                self.state.remove(str(data.get("id", "")))
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/servers/test":
                self._json({"job": self.state.test(data.get("id"), _bool(data.get("all", False)))})
            elif path == "/api/connect":
                self._json({"job": self.state.connect(str(data.get("id", "")), _bool(data.get("open_browser", False)))})
            elif path == "/api/disconnect":
                self.state.disconnect()
                self._json({"ok": True, "state": self.state.snapshot()})
            elif path == "/api/browser":
                self.state.open_browser()
                self._json({"ok": True})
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
            ".svg": "image/svg+xml",
            ".png": "image/png",
            ".ico": "image/x-icon",
        }
        self._send(200, candidate.read_bytes(), content_types.get(candidate.suffix, "application/octet-stream"))


class WebApplication:
    def __init__(self, host: str = "127.0.0.1", port: int = 0, base_dir: Optional[Path] = None):
        self.state = WebState(base_dir=base_dir)
        self.httpd = ThreadingHTTPServer((host, port), WebRequestHandler)
        self.httpd.daemon_threads = True
        self.httpd.state = self.state  # type: ignore[attr-defined]
        self.host = host
        self.port = int(self.httpd.server_address[1])

    @property
    def local_url(self) -> str:
        return "http://127.0.0.1:%d" % self.port

    def serve_forever(self) -> None:
        self.httpd.serve_forever()

    def close(self) -> None:
        self.state.close()
        self.httpd.shutdown()
        self.httpd.server_close()


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Arena Proxy Python web interface")
    parser.add_argument("--host", default="127.0.0.1", help="listen address (default: loopback)")
    parser.add_argument("--port", type=int, default=0, help="listen port (default: automatic)")
    parser.add_argument("--no-browser", action="store_true", help="do not open the local browser window")
    parser.add_argument("--data-dir", type=Path, default=None, help="server list directory")
    args = parser.parse_args(argv)
    app = WebApplication(args.host, args.port, args.data_dir)
    print("Arena Proxy is running at %s" % app.local_url, flush=True)
    print("Press Ctrl+C to stop. The browser uses only this local tunnel.", flush=True)
    if not args.no_browser:
        threading.Timer(0.4, lambda: webbrowser.open(app.local_url)).start()
    try:
        app.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        app.close()
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
