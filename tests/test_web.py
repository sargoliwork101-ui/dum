import json
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from arena_proxy.web import WebApplication


class WebApiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.app = WebApplication(host="127.0.0.1", port=0, base_dir=Path(self.temp.name))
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

    def test_index_and_state_are_served_locally(self):
        status, body = self.request("/")
        self.assertEqual(status, 200)
        self.assertIn('dir="rtl"', body.decode("utf-8"))
        self.assertIn("اتصال", body.decode("utf-8"))
        self.assertIn('content="#0b1020"', body.decode("utf-8"))
        self.assertIn('id="links-file"', body.decode("utf-8"))
        self.assertIn('id="save-log"', body.decode("utf-8"))
        self.assertIn('id="data-folder-button"', body.decode("utf-8"))
        status, state = self.json_request("/api/state")
        self.assertEqual(status, 200)
        self.assertEqual(state["servers"], [])
        self.assertIsNone(state["current"])
        status, script = self.request("/static/app.js")
        self.assertEqual(status, 200)
        self.assertIn("connectSelected", script.decode("utf-8"))

    def test_add_settings_and_remove_server(self):
        link = "trojan://secret@example.com:443?security=tls&sni=example.com"
        status, result = self.json_request("/api/servers/add", "POST", {"text": link})
        self.assertEqual(status, 200)
        self.assertEqual(result["added"], 1)
        server = result["state"]["servers"][0]
        self.assertNotIn("link", server)
        self.assertNotIn("outbound", server)
        status, result = self.json_request("/api/settings", "POST", {"timeout": 22, "workers": 2})
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["settings"]["timeout"], 22)
        status, result = self.json_request("/api/servers/remove", "POST", {"id": server["id"]})
        self.assertEqual(status, 200)
        self.assertEqual(result["state"]["servers"], [])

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


if __name__ == "__main__":
    unittest.main()
