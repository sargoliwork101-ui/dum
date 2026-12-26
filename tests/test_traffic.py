import json
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from arena_proxy.traffic import TrafficMonitor, read_xray_metrics


class TrafficMonitorTests(unittest.TestCase):
    def test_classic_counters_and_connection_metadata(self):
        monitor = TrafficMonitor("local test", "classic")
        identifier = monitor.begin("example.com:443")
        monitor.connected(identifier)
        monitor.add_bytes(identifier, uplink=10, downlink=20)
        monitor.add_bytes(identifier, uplink=5, downlink=7)

        snapshot = monitor.snapshot(active=True)
        self.assertEqual(snapshot["uplink"], 15)
        self.assertEqual(snapshot["downlink"], 27)
        self.assertEqual(snapshot["active_connections"], 1)
        self.assertEqual(snapshot["events"][0]["destination"], "example.com:443")
        self.assertEqual(snapshot["events"][0]["status"], "active")

        monitor.finish(identifier)
        monitor.add_bytes(identifier, uplink=100, downlink=100)
        self.assertEqual(monitor.snapshot(active=False)["uplink"], 15)
        self.assertEqual(monitor.snapshot(active=False)["events"][0]["status"], "done")
        self.assertIsNotNone(monitor.snapshot(active=False)["events"][0]["ended_at"])

    def test_xray_samples_are_absolute_and_survive_missing_metrics(self):
        monitor = TrafficMonitor("xray test", "xray")
        first = monitor.snapshot(active=True, xray_metrics={"uplink": 100, "downlink": 200})
        self.assertEqual(first["uplink"], 100)
        self.assertEqual(first["downlink"], 200)
        self.assertTrue(first["metrics_available"])

        second = monitor.snapshot(active=True, xray_metrics={"uplink": 150, "downlink": 260})
        self.assertEqual(second["uplink"], 150)
        self.assertEqual(second["downlink"], 260)
        self.assertEqual(second["events"][0]["id"], "xray-in0")

        missing = monitor.snapshot(active=True)
        self.assertFalse(missing["metrics_available"])
        self.assertEqual(missing["uplink"], 150)
        self.assertEqual(missing["downlink"], 260)

        monitor.close()
        final = monitor.snapshot(active=False)
        self.assertFalse(final["active"])
        self.assertEqual(final["events"][0]["status"], "closed")
        self.assertIsNotNone(final["events"][0]["ended_at"])

    def test_empty_snapshot_is_json_friendly(self):
        snapshot = TrafficMonitor.empty_snapshot()
        self.assertFalse(snapshot["active"])
        self.assertEqual(snapshot["events"], [])
        json.dumps(snapshot)


class _MetricsHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/debug/vars":
            self.send_error(404)
            return
        body = json.dumps({
            "stats": {"inbound": {"in0": {"uplink": 123, "downlink": 456}}}
        }).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_args):
        pass


class XrayMetricsTests(unittest.TestCase):
    def test_reads_loopback_debug_vars(self):
        server = ThreadingHTTPServer(("127.0.0.1", 0), _MetricsHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            metrics = read_xray_metrics(server.server_address[1], timeout=2)
            self.assertEqual(metrics, {"uplink": 123, "downlink": 456})
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=2)

    def test_rejects_invalid_port(self):
        self.assertIsNone(read_xray_metrics(0))
        self.assertIsNone(read_xray_metrics(True))


if __name__ == "__main__":
    unittest.main()
