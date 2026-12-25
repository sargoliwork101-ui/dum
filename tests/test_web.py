import json
import tempfile
import threading
import time
import unittest
from pathlib import Path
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


if __name__ == "__main__":
    unittest.main()
