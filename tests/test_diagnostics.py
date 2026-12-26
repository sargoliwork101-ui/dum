import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

from arena_proxy.diagnostics import capture
from arena_proxy.engine import EngineError, test_server
from arena_proxy.models import Server, Settings
from arena_proxy.store import ServerStore
from arena_proxy.web import WebState


class DiagnosticRegressionTests(unittest.TestCase):
    def test_test_emits_stages_without_logging_credentials(self):
        server = Server(
            "diagnostic-server",
            "Diagnostic",
            "http",
            "example.com",
            8080,
            link="http://user:secret@example.com:8080",
        )
        connection = mock.Mock()
        connection.port = 12345
        logs = []
        with capture(logs.append), mock.patch(
            "arena_proxy.engine.connect_server", return_value=connection
        ), mock.patch(
            "arena_proxy.engine.request_through_proxy", return_value=(204, 12, 0)
        ):
            result = test_server(server, Settings(), mock.Mock())

        self.assertTrue(result.ok)
        text = "\n".join(logs)
        self.assertIn("Test start", text)
        self.assertIn("Test request", text)
        self.assertIn("Test response: HTTP 204", text)
        self.assertNotIn("secret", text)
        self.assertNotIn("user:", text)
        connection.close.assert_called_once_with()

    def test_connect_failure_is_visible_in_the_log(self):
        server = Server("offline", "Offline", "http", "example.com", 8080)
        logs = []
        with capture(logs.append), mock.patch(
            "arena_proxy.engine.connect_server", side_effect=EngineError("offline")
        ):
            result = test_server(server, Settings(), mock.Mock())

        self.assertFalse(result.ok)
        self.assertIn("Test error", "\n".join(logs))
        self.assertIn("offline", "\n".join(logs))

    def test_web_worker_forwards_engine_logs_to_the_export(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            state = WebState(
                base_dir=root,
                settings_path=root / "settings.json",
                system_proxy=mock.Mock(),
            )
            server = Server("web-log", "Web log", "http", "example.com", 8080)
            state.store.add_server(server)
            connection = mock.Mock()
            connection.port = 12345
            with mock.patch("arena_proxy.engine.connect_server", return_value=connection), mock.patch(
                "arena_proxy.engine.request_through_proxy", return_value=(204, 12, 0)
            ):
                job_id = state.test(server.id)
                for _ in range(100):
                    with state.lock:
                        job = dict(state.jobs[job_id])
                    if job["status"] != "running":
                        break
                    time.sleep(0.02)
            self.assertEqual(job["status"], "done")
            self.assertIn("Test response: HTTP 204", state.logs_text())
            state.close()

    def test_results_automatically_rerank_the_saved_list(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            store = ServerStore(root, root / "settings.json")
            slow = Server("slow", "Slow", "http", "slow.example", 80, ping=300, status="working")
            fast = Server("fast", "Fast", "http", "fast.example", 80, ping=40, status="working")
            unchecked = Server("unchecked", "Unchecked", "http", "unchecked.example", 80)
            for server in (slow, unchecked, fast):
                store.add_server(server, save=False)

            self.assertEqual([item.id for item in store.all()], ["fast", "slow", "unchecked"])
            store.mark_result(slow, 5, True)
            self.assertEqual([item.id for item in store.all()], ["slow", "fast", "unchecked"])
            store.mark_result(fast, 99999, False)
            self.assertEqual([item.id for item in store.all()], ["slow", "fast", "unchecked"])
            self.assertEqual(store.get(fast.url).status, "failed")


if __name__ == "__main__":
    unittest.main()
