import json
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from arena_proxy.discovery import DiscoveryResult
from arena_proxy.models import Server, TestResult
from arena_proxy.share_links import parse_classic
from arena_proxy.system_proxy import SystemProxyUnavailable
from arena_proxy.traffic import TrafficMonitor
from arena_proxy.web import WebApplication


class WebApiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.system_proxy = mock.Mock()
        self.system_proxy.activate.return_value = 1
        self.app = WebApplication(
            host="127.0.0.1", port=0, base_dir=Path(self.temp.name), system_proxy=self.system_proxy
        )
        self.thread = threading.Thread(target=self.app.serve_forever, daemon=True)
        self.thread.start()
        self.base = self.app.local_url

    def tearDown(self):
        self.app.state.close()
        self.app.httpd.shutdown()
        self.app.httpd.server_close()
        self.thread.join(timeout=3)
        self.temp.cleanup()

    def request(self, path, method="GET", payload=None):
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        request = Request(self.base + path, data=data, method=method, headers={"Content-Type": "application/json"})
        try:
            with urlopen(request, timeout=5) as response:
                body = response.read()
                return response.status, body
        except HTTPError as error:
            return error.code, error.read()

    def json_request(self, path, method="GET", payload=None):
        status, body = self.request(path, method, payload)
        return status, json.loads(body.decode("utf-8"))

    def wait_for_job(self, job_id):
        for _ in range(60):
            status, job = self.json_request("/api/jobs/" + job_id)
            self.assertEqual(status, 200)
            if job["status"] != "running":
                return job
            time.sleep(0.05)
        self.fail("connection job did not finish")

    def test_index_and_state_are_served_locally(self):
        status, body = self.request("/")
        self.assertEqual(status, 200)
        self.assertIn('dir="rtl"', body.decode("utf-8"))
        self.assertIn("اتصال", body.decode("utf-8"))
        self.assertIn('content="#0b1020"', body.decode("utf-8"))
        self.assertIn('id="links-file"', body.decode("utf-8"))
        self.assertIn('id="save-log"', body.decode("utf-8"))
        self.assertIn('id="data-folder-button"', body.decode("utf-8"))
        self.assertIn('id="job-progress"', body.decode("utf-8"))
        self.assertIn('id="job-progress-counts"', body.decode("utf-8"))
        self.assertIn('id="job-active-tests"', body.decode("utf-8"))
        self.assertIn('role="progressbar"', body.decode("utf-8"))
        self.assertIn('data-mode="simple"', body.decode("utf-8"))
        self.assertIn('data-mode="advanced"', body.decode("utf-8"))
        self.assertIn('data-ui-mode="simple"', body.decode("utf-8"))
        self.assertIn('id="view-traffic"', body.decode("utf-8"))
        self.assertIn('id="traffic-events"', body.decode("utf-8"))
        status, state = self.json_request("/api/state")
        self.assertEqual(status, 200)
        self.assertEqual(state["servers"], [])
        self.assertIsNone(state["current"])
        self.assertEqual(state["settings"]["ui_mode"], "simple")
        self.assertFalse(state["traffic"]["active"])
        self.assertEqual(state["traffic"]["events"], [])
        status, script = self.request("/static/app.js")
        self.assertEqual(status, 200)
        self.assertIn("connectSelected", script.decode("utf-8"))
        self.assertIn("renderJobProgress", script.decode("utf-8"))
        self.assertIn("testStageFa", script.decode("utf-8"))
        self.assertIn("changeUiMode", script.decode("utf-8"))
        self.assertIn("renderTraffic", script.decode("utf-8"))
        status, css = self.request("/static/styles.css")
        self.assertEqual(status, 200)
        self.assertIn("Vazirmatn", css.decode("utf-8"))
        self.assertNotIn("fonts.googleapis", css.decode("utf-8"))
        for weight in ("Regular", "Medium", "SemiBold", "Bold"):
            with urlopen(self.base + "/static/fonts/Vazirmatn-%s.woff2" % weight, timeout=5) as response:
                self.assertEqual(response.status, 200)
                self.assertEqual(response.headers.get_content_type(), "font/woff2")
                self.assertTrue(response.read().startswith(b"wOF2"))
        with urlopen(self.base + "/static/fonts/OFL.txt", timeout=5) as response:
            self.assertEqual(response.status, 200)
            self.assertIn(b"SIL OPEN FONT LICENSE", response.read().upper())

    def test_traffic_chart_has_separate_send_and_receive_series(self):
        status, body = self.request("/")
        self.assertEqual(status, 200)
        page = body.decode("utf-8")
        self.assertIn('id="traffic-chart"', page)
        self.assertIn("نمودار ارسال و دریافت", page)
        status, script = self.request("/static/app.js")
        self.assertEqual(status, 200)
        source = script.decode("utf-8")
        self.assertIn("function renderTrafficChart(events)", source)
        self.assertIn("renderTrafficChart(events);", source)
        self.assertIn("traffic-chart-bar uplink", source)
        self.assertIn("traffic-chart-bar downlink", source)
        status, css = self.request("/static/styles.css")
        self.assertEqual(status, 200)
        self.assertIn(".traffic-chart-track", css.decode("utf-8"))

    def test_connection_destination_and_browser_pickers_are_served(self):
        status, body = self.request("/")
        self.assertEqual(status, 200)
        page = body.decode("utf-8")
        for element_id in (
            "connection-dialog", "connection-form", "connection-target",
            "connection-browser", "browser-dialog", "browser-form", "browser-choice",
            "active-target",
        ):
            self.assertIn('id="%s"' % element_id, page)
        self.assertIn('value="browser"', page)
        self.assertIn('value="system"', page)
        self.assertIn('value="both"', page)
        status, script = self.request("/static/app.js")
        self.assertEqual(status, 200)
        self.assertIn("openConnectionDialog", script.decode("utf-8"))
        self.assertIn("openBrowserPicker", script.decode("utf-8"))

    def test_pagehide_notifies_server_even_for_bfcache(self):
        status, script = self.request("/static/app.js")
        self.assertEqual(status, 200)
        source = script.decode("utf-8")
        self.assertIn("window.addEventListener('pagehide', () => {", source)
        self.assertIn("closeBrowserSession();", source)
        self.assertNotIn("if (!event.persisted) closeBrowserSession();", source)

    def test_add_settings_and_remove_server(self):
        link = "trojan://secret@example.com:443?security=tls&sni=example.com"
        status, result = self.json_request("/api/servers/add", "POST", {"text": link})
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 1)
        server = result["state"]["servers"][0]
        self.assertNotIn("link", server)
        self.assertNotIn("outbound", server)
        status, result = self.json_request(
            "/api/settings", "POST", {"timeout": 22, "workers": 2, "auto_discover": False}
        )
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["settings"]["timeout"], 22)
        self.assertFalse(result["state"]["settings"]["auto_discover"])
        status, result = self.json_request("/api/servers/remove", "POST", {"id": server["id"]})
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["servers"], [])

    def test_ui_mode_is_persisted_and_validated(self):
        status, result = self.json_request("/api/settings", "POST", {"ui_mode": "advanced"})
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["settings"]["ui_mode"], "advanced")
        saved = json.loads(self.app.state.store.settings_path.read_text(encoding="utf-8"))
        self.assertEqual(saved["ui_mode"], "advanced")

        status, result = self.json_request("/api/settings", "POST", {"ui_mode": "unknown"})
        self.assertEqual(status, 400)
        self.assertIn("error", result)
        _status, state = self.json_request("/api/state")
        self.assertEqual(state["settings"]["ui_mode"], "advanced")

        status, result = self.json_request("/api/settings", "POST", {"ui_mode": "simple"})
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["settings"]["ui_mode"], "simple")

    def test_snapshot_sorts_working_servers_by_ping_first(self):
        servers = [
            Server("slow", "Slow", "http", "slow.example", 80, ping=250, status="working"),
            Server("failed", "Failed", "http", "failed.example", 80, status="failed"),
            Server("fast", "Fast", "http", "fast.example", 80, ping=35, status="working"),
        ]
        for server in servers:
            self.app.state.store.add_server(server, save=False)
        self.app.state.store.save()
        status, state = self.json_request("/api/state")
        self.assertEqual(status, 200)
        self.assertEqual([server["id"] for server in state["servers"]], ["fast", "slow", "failed"])

    def test_snapshot_caches_browser_discovery(self):
        browser = mock.Mock()
        browser.name = "Google Chrome"
        with mock.patch("arena_proxy.web.find_browsers", return_value=[browser]) as find:
            first = self.app.state.snapshot()
            second = self.app.state.snapshot()
        self.assertEqual(first["browsers"], ["Google Chrome"])
        self.assertEqual(second["browsers"], ["Google Chrome"])
        find.assert_called_once_with()

    def test_traffic_is_exposed_and_retained_after_disconnect(self):
        server = Server("traffic-server", "Traffic test", "http", "example.com", 8080)
        connection = mock.Mock()
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        connection.is_alive = True
        connection.xray = None
        connection.traffic = TrafficMonitor(server.name, "classic")
        identifier = connection.traffic.begin("example.com:443")
        connection.traffic.add_bytes(identifier, uplink=12, downlink=34)
        self.app.state.current = connection

        status, state = self.json_request("/api/state")
        self.assertEqual(status, 200)
        self.assertTrue(state["traffic"]["active"])
        self.assertEqual(state["traffic"]["uplink"], 12)
        self.assertEqual(state["traffic"]["downlink"], 34)
        self.assertEqual(state["traffic"]["events"][0]["destination"], "example.com:443")

        status, _result = self.json_request("/api/disconnect", "POST", {})
        self.assertEqual(status, 200)
        _status, state = self.json_request("/api/state")
        self.assertFalse(state["traffic"]["active"])
        self.assertEqual(state["traffic"]["uplink"], 12)
        self.assertEqual(state["traffic"]["downlink"], 34)
        self.assertEqual(state["traffic"]["active_connections"], 0)

    def test_removing_active_server_keeps_final_traffic(self):
        server = Server("remove-traffic-server", "Remove traffic test", "http", "example.com", 8080)
        self.app.state.store.add_server(server)
        connection = mock.Mock()
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        connection.is_alive = True
        connection.xray = None
        connection.traffic = TrafficMonitor(server.name, "classic")
        identifier = connection.traffic.begin("example.com:443")
        connection.traffic.add_bytes(identifier, uplink=21, downlink=55)
        self.app.state.current = connection

        self.app.state.remove(server.id)
        state = self.app.state.snapshot()
        self.assertIsNone(state["current"])
        self.assertFalse(state["traffic"]["active"])
        self.assertEqual(state["traffic"]["uplink"], 21)
        self.assertEqual(state["traffic"]["downlink"], 55)
        connection.close.assert_called_once_with()

    def test_single_test_reports_current_server_and_remaining(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        server = result["state"]["servers"][0]
        started = threading.Event()
        release = threading.Event()

        def fake_test(_server, *_args):
            callback = _args[-1] if _args else None
            if callback:
                callback("connecting")
            started.set()
            if not release.wait(3):
                return TestResult(False, message="timeout")
            if callback:
                callback("requesting")
            return TestResult(True, ping_ms=10)

        with mock.patch("arena_proxy.web.test_server", side_effect=fake_test):
            status, result = self.json_request("/api/servers/test", "POST", {"id": server["id"]})
            self.assertEqual(status, 200)
            job_id = result["job"]
            try:
                self.assertTrue(started.wait(2))
                for _ in range(30):
                    _status, job = self.json_request("/api/jobs/" + job_id)
                    if job["current_action"] == "connecting":
                        break
                    time.sleep(0.05)
                self.assertEqual(job["status"], "running")
                self.assertEqual(job["total"], 1)
                self.assertEqual(job["completed"], 0)
                self.assertEqual(job["remaining"], 1)
                self.assertEqual(job["progress"], 0)
                self.assertEqual(job["current_server"], server["name"])
                self.assertEqual(job["active_tests"][0]["stage"], "connecting")
            finally:
                release.set()
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.05)
        self.assertEqual(job["status"], "done")
        self.assertEqual(job["completed"], 1)
        self.assertEqual(job["remaining"], 0)
        self.assertEqual(job["progress"], 100)
        self.assertEqual(job["active_tests"], [])

    def test_background_test_updates_job_and_server(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        status, result = self.json_request("/api/servers/test", "POST", {"id": identifier})
        self.assertEqual(status, 200)
        job_id = result["job"]
        for _ in range(30):
            _status, job = self.json_request("/api/jobs/" + job_id)
            if job["status"] != "running":
                break
            time.sleep(0.1)
        self.assertEqual(job["status"], "done")
        _status, state = self.json_request("/api/state")
        self.assertEqual(state["servers"][0]["status"], "failed")

    def test_test_all_job_reports_progress(self):
        status, result = self.json_request(
            "/api/servers/add",
            "POST",
            {"text": "http://127.0.0.1:1\nhttp://127.0.0.1:2", "own": True},
        )
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 2)
        self.app.state.settings.workers = 2
        both_started = threading.Barrier(2)
        release = threading.Event()

        def fake_test(server, *_args):
            callback = _args[-1] if _args else None
            if callback:
                callback("connecting")
                callback("requesting")
            both_started.wait(timeout=2)
            if server.port == 1:
                if callback:
                    callback("checking")
                return TestResult(True, ping_ms=10)
            release.wait(3)
            if callback:
                callback("checking")
            return TestResult(False, message="finished")

        with mock.patch("arena_proxy.web.test_server", side_effect=fake_test):
            status, result = self.json_request("/api/servers/test", "POST", {"all": True})
            self.assertEqual(status, 200)
            job_id = result["job"]
            try:
                for _ in range(50):
                    _status, job = self.json_request("/api/jobs/" + job_id)
                    if job["status"] == "running" and job["completed"] == 1:
                        break
                    time.sleep(0.05)
                self.assertEqual(job["status"], "running")
                self.assertEqual(job["completed"], 1)
                self.assertEqual(job["total"], 2)
                self.assertEqual(job["progress"], 50)
                self.assertEqual(job["remaining"], 1)
                self.assertEqual(len(job["active_tests"]), 1)
                self.assertEqual(job["active_tests"][0]["stage"], "requesting")
                self.assertEqual(job["current_server"], job["active_tests"][0]["name"])
            finally:
                release.set()
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "done")
        self.assertEqual(job["completed"], 2)
        self.assertEqual(job["progress"], 100)
        self.assertEqual(job["remaining"], 0)
        self.assertEqual(job["active_tests"], [])

    def test_clear_logs_and_validation(self):
        status, _ = self.json_request("/api/logs/clear", "POST", {})
        self.assertEqual(status, 200)
        status, result = self.json_request("/api/state")
        self.assertEqual(result["logs"], [])
        status, result = self.json_request("/api/servers/test", "POST", {})
        self.assertEqual(status, 400)
        self.assertIn("error", result)

    def test_refresh_export_and_invalid_link_feedback(self):
        link = "trojan://secret@example.com:443?security=tls&sni=example.com"
        status, result = self.json_request("/api/servers/add", "POST", {"text": link})
        self.assertEqual(status, 200)
        self.assertEqual(len(result["ids"]), 1)
        # Simulate an external edit: the in-memory map is empty, but the saved
        # file still contains the link and Refresh must restore it.
        self.app.state.store.servers.clear()
        status, result = self.json_request("/api/servers/refresh", "POST", {})
        self.assertEqual(status, 200)
        self.assertEqual(len(result["state"]["servers"]), 1)
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "shadowtls://not-supported"}
        )
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 0)
        self.assertTrue(result["errors"])
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://example.com:8080\nshadowtls://bad"}
        )
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 1)
        self.assertTrue(result["errors"])
        self.app.state.log("export-check")
        status, body = self.request("/api/logs/export")
        self.assertEqual(status, 200)
        self.assertIn(b"export-check", body)

    def test_socks5h_file_style_input_and_data_folder(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "socks5h://127.0.0.1:1080", "own": True}
        )
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 1)
        with mock.patch("arena_proxy.web.subprocess.Popen") as popen:
            status, result = self.json_request("/api/data-folder", "POST", {})
        self.assertEqual(status, 200)
        self.assertEqual(result["path"], str(self.app.state.store.base_dir))
        popen.assert_called_once()
        status, result = self.json_request(
            "/api/xray/check", "POST", {"path": str(Path(self.temp.name) / "missing-xray")}
        )
        self.assertEqual(status, 400)
        self.assertIn("error", result)

    def test_import_with_no_supported_links_reports_an_error(self):
        with mock.patch("arena_proxy.web.urlopen") as urlopen:
            urlopen.return_value.__enter__.return_value.read.return_value = b"shadowtls://bad"
            status, result = self.json_request(
                "/api/servers/import", "POST", {"url": "https://example.com/list.txt"}
            )
            self.assertEqual(status, 200)
            job_id = result["job"]
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "error")
        self.assertTrue(job["error"])

    def test_auto_connect_option_is_honored(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        self.app.state.settings.auto_connect = True
        connection = mock.Mock()
        connection.is_alive = True
        connection.proxy_url = "socks5://127.0.0.1:12345"
        with mock.patch("arena_proxy.web.connect_server", return_value=connection), mock.patch.object(
            self.app.state, "open_browser"
        ) as open_browser:
            status, result = self.json_request(
                "/api/connect", "POST", {"id": identifier, "open_browser": False}
            )
            self.assertEqual(status, 200)
            job_id = result["job"]
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
            self.assertEqual(job["status"], "done")
            open_browser.assert_called_once_with()
            self.system_proxy.activate.assert_called_once_with(connection.proxy_url)

    def test_explicit_browser_target_uses_selected_browser_and_private_bridge(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        server = next(iter(self.app.state.store.servers.values()))
        connection = mock.Mock()
        connection.is_alive = True
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        connection.browser_proxy_url.return_value = "http://127.0.0.1:4321"
        chrome = mock.Mock()
        chrome.name = "Google Chrome"
        chrome.path = "/fake/chrome"
        chrome.kind = "chromium"
        firefox = mock.Mock()
        firefox.name = "Firefox"
        firefox.path = "/fake/firefox"
        firefox.kind = "firefox"
        with mock.patch("arena_proxy.web.connect_server", return_value=connection), mock.patch(
            "arena_proxy.web.find_browsers", return_value=[chrome, firefox]
        ), mock.patch("arena_proxy.web.launch_browser") as launch, mock.patch(
            "arena_proxy.web.app_data_dir", return_value=Path(self.temp.name)
        ):
            status, result = self.json_request(
                "/api/connect", "POST",
                {"id": identifier, "target": "browser", "browser_name": "Firefox"},
            )
            self.assertEqual(status, 200)
            job = self.wait_for_job(result["job"])
            self.assertEqual(job["status"], "done", job)
            self.system_proxy.activate.assert_not_called()
            connection.browser_proxy_url.assert_called_once_with()
            launch.assert_called_once()
            self.assertIs(launch.call_args[0][0], firefox)
            self.assertEqual(launch.call_args[0][1], "http://127.0.0.1:4321")
            self.assertTrue(launch.call_args[1]["browser_proxy"])
            self.assertEqual(self.app.state._connection_target, "browser")
            self.assertEqual(self.app.state._connection_browser, "Firefox")

    def test_explicit_browser_target_requires_a_browser_choice(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        with mock.patch("arena_proxy.web.connect_server") as connect:
            status, result = self.json_request(
                "/api/connect", "POST", {"id": identifier, "target": "browser"}
            )
            self.assertEqual(status, 400)
            self.assertIn("browser", result["error"].lower())
            connect.assert_not_called()
            status, result = self.json_request(
                "/api/connect", "POST", {"id": identifier, "target": "unknown"}
            )
            self.assertEqual(status, 400)
            connect.assert_not_called()

    def test_explicit_system_target_without_browser_request_does_not_open_a_browser(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        server = next(iter(self.app.state.store.servers.values()))
        connection = mock.Mock()
        connection.is_alive = True
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        with mock.patch("arena_proxy.web.connect_server", return_value=connection), mock.patch(
            "arena_proxy.web.launch_browser"
        ) as launch:
            status, result = self.json_request(
                "/api/connect", "POST",
                {"id": identifier, "target": "system", "open_browser": False},
            )
            self.assertEqual(status, 200)
            job = self.wait_for_job(result["job"])
            self.assertEqual(job["status"], "done", job)
            self.system_proxy.activate.assert_called_once_with(connection.proxy_url)
            launch.assert_not_called()
            connection.browser_proxy_url.assert_not_called()
            self.assertEqual(self.app.state._connection_target, "system")

    def test_explicit_system_browser_request_requires_a_browser_choice(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        with mock.patch("arena_proxy.web.connect_server") as connect:
            status, result = self.json_request(
                "/api/connect", "POST",
                {"id": identifier, "target": "system", "open_browser": True},
            )
            self.assertEqual(status, 400)
            self.assertIn("browser", result["error"].lower())
            connect.assert_not_called()

    def test_unavailable_system_proxy_keeps_local_tunnel_but_never_opens_direct_browser(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        server = next(iter(self.app.state.store.servers.values()))
        connection = mock.Mock()
        connection.is_alive = True
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        self.system_proxy.activate.side_effect = SystemProxyUnavailable("no gsettings")
        browser = mock.Mock()
        browser.name = "Google Chrome"
        browser.path = "/fake/chrome"
        browser.kind = "chromium"
        with mock.patch("arena_proxy.web.connect_server", return_value=connection), mock.patch(
            "arena_proxy.web.find_browsers", return_value=[browser]
        ), mock.patch("arena_proxy.web.launch_browser") as launch:
            status, result = self.json_request(
                "/api/connect", "POST", {"id": identifier, "open_browser": True}
            )
            self.assertEqual(status, 200)
            job_id = result["job"]
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
            self.assertEqual(job["status"], "done")
            self.assertIn("System proxy unavailable", job["warning"])
            self.assertIs(self.app.state.current, connection)
            connection.close.assert_not_called()
            launch.assert_not_called()
            status, state = self.json_request("/api/state")
            self.assertFalse(state["current"]["system_proxy"])
            self.assertIn("no gsettings", state["current"]["system_proxy_error"])
            status, _result = self.json_request("/api/browser", "POST", {})
            self.assertEqual(status, 400)
            launch.assert_not_called()

    def test_browser_launch_and_disconnect_use_the_active_tunnel(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        server = next(iter(self.app.state.store.servers.values()))
        connection = mock.Mock()
        connection.is_alive = True
        connection.server = server
        connection.proxy_url = "socks5://127.0.0.1:12345"
        self.app.state.current = connection
        browser = mock.Mock()
        browser.name = "Google Chrome"
        browser.path = "/fake/chrome"
        browser.kind = "chromium"
        with mock.patch("arena_proxy.web.find_browsers", return_value=[browser]), mock.patch(
            "arena_proxy.web.launch_browser"
        ) as launch:
            status, result = self.json_request("/api/browser", "POST", {})
        self.assertEqual(status, 200)
        launch.assert_called_once()
        self.system_proxy.activate.assert_called_once_with(connection.proxy_url)
        status, result = self.json_request("/api/disconnect", "POST", {})
        self.assertEqual(status, 200)
        self.assertIsNone(result["state"]["current"])
        connection.close.assert_called_once_with()
        self.system_proxy.restore.assert_called_once_with(1)

    def test_disconnect_retries_proxy_cleanup_after_restore_failure(self):
        connection = mock.Mock()
        self.app.state.current = connection
        self.app.state._system_proxy_token = 1
        self.system_proxy.restore.side_effect = RuntimeError("temporary backend failure")
        self.app.state.disconnect()
        self.system_proxy.close.assert_called()
        self.assertIsNone(self.app.state.current)
        self.assertIsNone(self.app.state._system_proxy_token)

    def test_browser_endpoint_forwards_the_selected_browser(self):
        with mock.patch.object(self.app.state, "open_browser") as open_browser:
            status, result = self.json_request(
                "/api/browser", "POST", {"browser_name": "Firefox"}
            )
        self.assertEqual(status, 200)
        self.assertTrue(result["ok"])
        open_browser.assert_called_once_with("Firefox")

    def test_discovery_endpoint_adds_validated_servers(self):
        server = parse_classic("http://example.com:8080")
        discovery = DiscoveryResult([server], [], 0, 1)
        with mock.patch("arena_proxy.web.discover_servers", return_value=discovery):
            status, result = self.json_request("/api/servers/discover", "POST", {})
            self.assertEqual(status, 200)
            job_id = result["job"]
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "done")
        _status, state = self.json_request("/api/state")
        self.assertEqual(len(state["servers"]), 1)
        self.assertEqual(state["servers"][0]["address"], "example.com:8080")

    def test_discovery_job_reports_progress_metadata(self):
        server = parse_classic("http://example.com:8080")
        started = threading.Event()
        release = threading.Event()

        def fake_discover(progress):
            progress(1, 2)
            started.set()
            release.wait(3)
            return DiscoveryResult([server], [], 0, 2)

        with mock.patch("arena_proxy.web.discover_servers", side_effect=fake_discover):
            status, result = self.json_request("/api/servers/discover", "POST", {})
            self.assertEqual(status, 200)
            job_id = result["job"]
            try:
                self.assertTrue(started.wait(2))
                _status, job = self.json_request("/api/jobs/" + job_id)
                self.assertEqual(job["status"], "running")
                self.assertEqual(job["completed"], 1)
                self.assertEqual(job["total"], 2)
                self.assertEqual(job["progress"], 50)
            finally:
                release.set()
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "done")

    def test_browser_session_close_ignores_a_stale_page(self):
        status, opened = self.json_request("/api/session/open", "POST", {"session_id": "page-one"})
        self.assertEqual(status, 200)
        self.assertEqual(opened["session_id"], "page-one")
        first = mock.Mock()
        first.is_alive = True
        self.app.state.current = first
        status, closed = self.json_request("/api/session/close", "POST", {"session_id": "page-one"})
        self.assertEqual(status, 200)
        self.assertTrue(closed["closed"])
        self.assertIsNone(self.app.state.current)
        first.close.assert_called_once_with()

        self.json_request("/api/session/open", "POST", {"session_id": "page-two"})
        second = mock.Mock()
        second.is_alive = True
        self.app.state.current = second
        status, closed = self.json_request("/api/session/close", "POST", {"session_id": "page-one"})
        self.assertEqual(status, 200)
        self.assertFalse(closed["closed"])
        self.assertIs(self.app.state.current, second)
        second.close.assert_not_called()
        self.json_request("/api/session/close", "POST", {"session_id": "page-two"})
        self.assertIsNone(self.app.state.current)

    def test_closing_page_cancels_a_pending_connection(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        self.json_request("/api/session/open", "POST", {"session_id": "pending-page"})
        started = threading.Event()
        release = threading.Event()
        connection = mock.Mock()
        connection.is_alive = True
        connection.proxy_url = "socks5://127.0.0.1:12345"

        def fake_connect(*_args):
            started.set()
            release.wait(3)
            return connection

        with mock.patch("arena_proxy.web.connect_server", side_effect=fake_connect):
            status, result = self.json_request(
                "/api/connect", "POST", {"id": identifier, "session_id": "pending-page"}
            )
            self.assertEqual(status, 200)
            job_id = result["job"]
            self.assertTrue(started.wait(2))
            self.json_request("/api/session/close", "POST", {"session_id": "pending-page"})
            release.set()
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "error")
        self.assertIsNone(self.app.state.current)
        connection.close.assert_called_once_with()

    def test_disconnect_cancels_a_pending_connection(self):
        status, result = self.json_request(
            "/api/servers/add", "POST", {"text": "http://127.0.0.1:1", "own": True}
        )
        self.assertEqual(status, 200)
        identifier = result["state"]["servers"][0]["id"]
        started = threading.Event()
        release = threading.Event()
        connection = mock.Mock()
        connection.is_alive = True
        connection.proxy_url = "socks5://127.0.0.1:12345"

        def fake_connect(*_args):
            started.set()
            release.wait(3)
            return connection

        with mock.patch("arena_proxy.web.connect_server", side_effect=fake_connect):
            status, result = self.json_request("/api/connect", "POST", {"id": identifier})
            self.assertEqual(status, 200)
            job_id = result["job"]
            self.assertTrue(started.wait(2))
            self.json_request("/api/disconnect", "POST", {})
            release.set()
            for _ in range(30):
                _status, job = self.json_request("/api/jobs/" + job_id)
                if job["status"] != "running":
                    break
                time.sleep(0.1)
        self.assertEqual(job["status"], "error")
        self.assertIsNone(self.app.state.current)
        connection.close.assert_called_once_with()
        self.system_proxy.activate.assert_not_called()


class BrowserLifecycleTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.system_proxy = mock.Mock()
        self.system_proxy.activate.return_value = 1
        self.app = WebApplication(
            host="127.0.0.1",
            port=0,
            base_dir=Path(self.temp.name),
            system_proxy=self.system_proxy,
            browser_lifecycle=True,
            session_timeout=5,
            close_grace=0.08,
        )
        self.app.state.lifecycle_interval = 0.02
        self.thread = threading.Thread(target=self.app.serve_forever, daemon=True)
        self.thread.start()
        self.base = self.app.local_url

    def tearDown(self):
        self.app.close()
        self.thread.join(timeout=3)
        self.temp.cleanup()

    def json_request(self, path, payload):
        request = Request(
            self.base + path,
            data=json.dumps(payload).encode("utf-8"),
            method="POST",
            headers={"Content-Type": "application/json"},
        )
        with urlopen(request, timeout=3) as response:
            return json.loads(response.read().decode("utf-8"))

    def assert_server_stopped(self):
        self.thread.join(timeout=3)
        self.assertFalse(self.thread.is_alive(), "the HTTP serve loop is still running")
        for _ in range(50):
            if self.app._server_closed:
                break
            time.sleep(0.02)
        self.assertTrue(self.app._server_closed, "the HTTP socket was not closed")

    def test_last_page_close_stops_server_and_tunnel(self):
        self.json_request("/api/session/open", {"session_id": "last-page"})
        connection = mock.Mock()
        connection.is_alive = True
        self.app.state.current = connection
        result = self.json_request(
            "/api/session/close", {"session_id": "last-page", "graceful": True}
        )
        self.assertTrue(result["closed"])
        self.assert_server_stopped()
        connection.close.assert_called_once_with()
        self.assertIsNone(self.app.state.current)

    def test_non_graceful_last_page_close_stops_server(self):
        self.json_request("/api/session/open", {"session_id": "immediate-page"})
        connection = mock.Mock()
        connection.is_alive = True
        self.app.state.current = connection
        result = self.json_request(
            "/api/session/close", {"session_id": "immediate-page", "graceful": False}
        )
        self.assertTrue(result["closed"])
        self.assert_server_stopped()
        connection.close.assert_called_once_with()
        self.assertIsNone(self.app.state.current)

    def test_last_page_close_closes_background_tunnels_too(self):
        self.json_request("/api/session/open", {"session_id": "last-page-with-test"})
        active = mock.Mock()
        active.is_alive = True
        background = mock.Mock()
        self.app.state.current = active
        self.app.state._runtime.register(background)

        self.json_request(
            "/api/session/close", {"session_id": "last-page-with-test", "graceful": False}
        )

        self.assert_server_stopped()
        active.close.assert_called_once_with()
        background.close.assert_called_once_with()

    def test_missing_heartbeat_also_stops_server(self):
        # No close beacon is sent in this test: the server-side timeout must
        # provide the fallback when a browser crashes or the request is lost.
        self.app.state.session_timeout = 0.1
        self.app.state.close_grace = 0
        self.json_request("/api/session/open", {"session_id": "silent-page"})
        connection = mock.Mock()
        connection.is_alive = True
        self.app.state.current = connection
        self.assert_server_stopped()
        connection.close.assert_called_once_with()

    def test_closing_one_of_two_pages_keeps_the_app_alive(self):
        self.json_request("/api/session/open", {"session_id": "page-one"})
        self.json_request("/api/session/open", {"session_id": "page-two"})
        connection = mock.Mock()
        connection.is_alive = True
        self.app.state.current = connection
        self.json_request("/api/session/close", {"session_id": "page-one", "graceful": True})
        time.sleep(0.2)
        self.assertTrue(self.thread.is_alive())
        self.assertIs(self.app.state.current, connection)
        connection.close.assert_not_called()
        self.json_request("/api/session/close", {"session_id": "page-two", "graceful": True})
        self.assert_server_stopped()
        connection.close.assert_called_once_with()

    def test_late_heartbeat_does_not_reopen_a_closed_page(self):
        self.app.state.close_grace = 5
        self.json_request("/api/session/open", {"session_id": "closing-page"})
        self.json_request("/api/session/close", {"session_id": "closing-page", "graceful": True})
        result = self.json_request("/api/session/heartbeat", {"session_id": "closing-page"})
        self.assertFalse(result["active"])
        self.assertEqual(self.app.state.browser_sessions["closing-page"]["status"], "closing")

    def test_graceful_close_restores_proxy_and_reload_resumes_it(self):
        self.app.state.close_grace = 5
        self.json_request("/api/session/open", {"session_id": "old-page"})
        connection = mock.Mock()
        connection.is_alive = True
        connection.proxy_url = "socks5://127.0.0.1:12345"
        self.app.state.current = connection
        self.app.state._system_proxy_token = 1
        self.app.state._connection_target = "system"

        result = self.json_request(
            "/api/session/close", {"session_id": "old-page", "graceful": True}
        )
        self.assertTrue(result["closed"])
        self.system_proxy.close.assert_called()
        connection.close.assert_not_called()
        self.assertIs(self.app.state.current, connection)
        self.assertTrue(self.app.state._system_proxy_suspended)
        self.assertIsNone(self.app.state._system_proxy_token)
        self.assertTrue(self.thread.is_alive())

        self.json_request("/api/session/open", {"session_id": "new-page"})
        self.system_proxy.activate.assert_called_once_with(connection.proxy_url)
        self.assertFalse(self.app.state._system_proxy_suspended)
        self.assertEqual(self.app.state._system_proxy_token, 1)
        connection.close.assert_not_called()

    def test_reload_during_grace_cancels_shutdown(self):
        self.json_request("/api/session/open", {"session_id": "old-page"})
        self.json_request("/api/session/close", {"session_id": "old-page", "graceful": True})
        self.json_request("/api/session/open", {"session_id": "new-page"})
        time.sleep(0.2)
        self.assertTrue(self.thread.is_alive())
        result = self.json_request("/api/session/heartbeat", {"session_id": "new-page"})
        self.assertTrue(result["active"])


if __name__ == "__main__":
    unittest.main()
