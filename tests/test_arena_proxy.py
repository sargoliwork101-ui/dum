import base64
import http.client
import json
import select
import socket
import socketserver
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest import mock
from pathlib import Path
from urllib.parse import quote

from arena_proxy.engine import (
    ClassicTunnel,
    HttpProxyBridge,
    ProxyConnection,
    XrayManager,
    request_through_proxy,
    test_server,
)
from arena_proxy.models import Server, Settings
from arena_proxy.share_links import (
    ShareLinkError,
    extract_links,
    parse_classic,
    parse_share_link,
)
from arena_proxy.store import ServerStore


UUID = "11111111-1111-1111-1111-111111111111"
PBK = "A" * 43
PIN = "a" * 64


class ShareLinkTests(unittest.TestCase):
    def test_vless_reality(self):
        link = (
            "vless://%s@example.com:443?security=reality&type=tcp&encryption=none"
            "&pbk=%s&sid=abcd&sni=example.com&fp=hellochrome_58#name" % (UUID, PBK)
        )
        server = parse_share_link(link)
        self.assertEqual(server.kind, "xray")
        self.assertEqual(server.port, 443)
        stream = server.outbound["streamSettings"]
        self.assertEqual(stream["security"], "reality")
        self.assertEqual(stream["realitySettings"]["fingerprint"], "chrome")
        self.assertNotIn("#name", server.link)

    def test_tls_ech_pin_and_native_fingerprint(self):
        link = (
            "trojan://secret@example.com:443?security=tls&sni=example.com"
            "&fp=hellochrome_120&ech=AQID&pcs=%s" % PIN
        )
        server = parse_share_link(link)
        tls = server.outbound["streamSettings"]["tlsSettings"]
        self.assertEqual(tls["echConfigList"], "AQID")
        self.assertEqual(tls["fingerprint"], "hellochrome_120")
        self.assertEqual(tls["pinnedPeerCertSha256"], PIN)

    def test_invalid_ech_and_private_hosts_are_rejected(self):
        with self.assertRaises(ShareLinkError):
            parse_share_link("vless://id@127.0.0.1:443?security=tls")
        with self.assertRaises(ShareLinkError):
            parse_share_link(
                "trojan://secret@example.com:443?security=tls&ech=https://127.0.0.1/dns-query"
            )
        with self.assertRaises(ShareLinkError):
            parse_share_link("trojan://secret@example.com:443?security=tls&ech=!!!")

    def test_finalmask_is_whitelisted(self):
        fragment = {
            "tcp": [
                {
                    "type": "fragment",
                    "settings": {
                        "packets": "tlshello",
                        "lengths": ["10", "20"],
                        "delays": ["1"],
                        "unknown": "do-not-copy",
                    },
                }
            ]
        }
        link = (
            "trojan://secret@example.com:443?security=tls&sni=example.com&fm=%s"
            % quote(json.dumps(fragment), safe="")
        )
        server = parse_share_link(link)
        finalmask = server.outbound["streamSettings"]["finalmask"]
        settings = finalmask["tcp"][0]["settings"]
        self.assertEqual(settings["lengths"], ["10", "20"])
        self.assertNotIn("unknown", settings)

    def test_hysteria2_gecko_and_default_port(self):
        server = parse_share_link(
            "hy2://secret@example.com?obfs=gecko&obfs-password=pw&sni=example.com"
            "&minpacketsize=600&maxpacketsize=900"
        )
        self.assertEqual(server.port, 443)
        stream = server.outbound["streamSettings"]
        self.assertEqual(stream["finalmask"]["udp"][0]["settings"]["packetSize"], "600-900")
        with self.assertRaises(ShareLinkError):
            parse_share_link(
                "hy2://secret@example.com?obfs=gecko&obfs-password=pw&minpacketsize=900&maxpacketsize=600"
            )

    def test_vmess_json_and_shadowsocks(self):
        document = {
            "add": "example.com",
            "port": "443",
            "id": UUID,
            "net": "ws",
            "type": "none",
            "host": "example.com",
            "path": "/socket",
            "tls": "tls",
            "sni": "example.com",
            "fp": "hellofirefox_120",
        }
        encoded = base64.b64encode(json.dumps(document).encode()).decode()
        server = parse_share_link("vmess://" + encoded)
        self.assertEqual(server.outbound["protocol"], "vmess")
        self.assertEqual(server.outbound["streamSettings"]["wsSettings"]["path"], "/socket")
        ss = parse_share_link("ss://YWVzLTI1Ni1nY206cGFzc3dvcmQ=@example.com:8388")
        self.assertEqual(ss.outbound["protocol"], "shadowsocks")
        self.assertEqual(ss.port, 8388)

    def test_legacy_reality_ech_and_gecko_representatives(self):
        uuid = "11111111-2222-3333-4444-555555555555"
        fragment = '{"tcp":[{"type":"fragment","settings":{"packets":"tlshello","length":"100-200","delay":"10-20"}}]}'
        reality = (
            "vless://%s@example.com:443?security=reality&type=raw&sni=www.microsoft.com"
            "&pbk=%s&sid=abcd&fp=HelloChrome_120&flow=xtls-rprx-vision&fm=%s"
            % (uuid, PBK, quote(fragment, safe=""))
        )
        server = parse_share_link(reality)
        self.assertEqual(server.outbound["streamSettings"]["realitySettings"]["fingerprint"], "hellochrome_120")
        self.assertEqual(len(server.outbound["streamSettings"]["finalmask"]["tcp"]), 1)
        ech = "AF7+DQBaAAAgACA51i3Ssu4wUMV4FNCc8iRX5J+YC4Bhigz9sacl2lCfSQAkAAEAAQABAAIAAQADAAIAAQACAAIAAgADAAMAAQADAAIAAwADAAtleGFtcGxlLmNvbQAA"
        tls = parse_share_link(
            "vless://%s@example.com:443?security=tls&type=raw&sni=example.com&ech=%s"
            % (uuid, quote(ech, safe=""))
        )
        self.assertEqual(tls.outbound["streamSettings"]["tlsSettings"]["echConfigList"], ech)
        dns = parse_share_link(
            "vless://%s@example.com:443?security=tls&type=raw&sni=example.com&ech=%s"
            % (uuid, quote("cloudflare-ech.com+https://1.1.1.1/dns-query", safe=""))
        )
        self.assertEqual(
            dns.outbound["streamSettings"]["tlsSettings"]["echConfigList"],
            "cloudflare-ech.com+https://1.1.1.1/dns-query",
        )
        hy = parse_share_link(
            "hysteria2://password@example.com:443?obfs=gecko&obfs-password=secret&sni=example.com&ech=%s"
            % quote(ech, safe="")
        )
        self.assertEqual(hy.outbound["streamSettings"]["finalmask"]["udp"][0]["settings"]["packetSize"], "512-1200")

    def test_classic_private_policy_and_base64_extraction(self):
        with self.assertRaises(ShareLinkError):
            parse_classic("http://127.0.0.1:8080")
        self.assertEqual(parse_classic("http://127.0.0.1:8080", allow_private=True).port, 8080)
        with self.assertRaises(ShareLinkError):
            parse_classic("http://example.com:0")
        raw = "vless://id@example.com:443?security=tls"
        encoded = base64.b64encode(raw.encode()).decode()
        self.assertEqual(extract_links(encoded), [raw])


class StoreTests(unittest.TestCase):
    def test_working_servers_are_sorted_by_ping_and_saved_status_is_restored(self):
        with tempfile.TemporaryDirectory() as directory:
            store = ServerStore(Path(directory), Path(directory) / "settings.json")
            slow = Server("slow", "Slow", "http", "slow.example", 80, ping=300, status="working")
            fast = Server("fast", "Fast", "http", "fast.example", 80, ping=40, status="working")
            failed = Server("failed", "Failed", "http", "failed.example", 80, status="failed")
            unchecked = Server("unchecked", "Unchecked", "http", "unchecked.example", 80)
            for server in (slow, failed, fast, unchecked):
                store.add_server(server, save=False)
            store.save()
            self.assertEqual([item.id for item in store.all()], ["fast", "slow", "failed", "unchecked"])

            store.saved_path.write_text(
                "http://fast.example:80|40|-|2026-12-22\n"
                "http://failed.example:80|99999|-|2026-12-20\n"
                "http://unchecked.example:80|99999|-|-\n",
                encoding="utf-8",
            )
            store.load()
            self.assertEqual(store.get("http://fast.example:80").status, "working")
            self.assertEqual(store.get("http://failed.example:80").status, "failed")
            self.assertEqual(store.get("http://unchecked.example:80").status, "unchecked")

    def test_saved_round_trip_and_unknown_line_preservation(self):
        with tempfile.TemporaryDirectory() as directory:
            store = ServerStore(Path(directory), Path(directory) / "settings.json")
            link = "trojan://secret@example.com:443?security=tls&sni=example.com"
            added, errors = store.add_text(link)
            self.assertEqual(len(added), 1)
            self.assertEqual(errors, [])
            store.saved_path.write_text(
                store.saved_path.read_text() + "future://keep-me|1|-|-\n", encoding="utf-8"
            )
            store.load()
            store.save()
            self.assertIn("future://keep-me", store.saved_path.read_text())
            self.assertEqual(len(store.servers), 1)
            store.settings.timeout = 22
            store.save_settings()
            self.assertEqual(ServerStore(Path(directory), Path(directory) / "settings.json").settings.timeout, 22)

    def test_xray_config_is_loopback_and_tagged(self):
        server = parse_share_link("trojan://secret@example.com:443?security=tls&sni=example.com")
        config = XrayManager.config_for(server, 23456)
        self.assertEqual(config["inbounds"][0]["listen"], "127.0.0.1")
        self.assertEqual(config["inbounds"][0]["port"], 23456)
        self.assertEqual(config["outbounds"][0]["tag"], "out0")
        self.assertEqual(config["routing"]["rules"][0]["outboundTag"], "out0")
        self.assertNotIn("metrics", config)

    def test_xray_metrics_config_is_loopback_and_enabled(self):
        server = parse_share_link("trojan://secret@example.com:443?security=tls&sni=example.com")
        config = XrayManager.config_for(server, 23456, metrics_port=23457)
        self.assertEqual(config["metrics"], {"listen": "127.0.0.1:23457"})
        self.assertEqual(config["stats"], {})
        self.assertTrue(config["policy"]["system"]["statsInboundUplink"])
        self.assertTrue(config["policy"]["system"]["statsInboundDownlink"])


class TestProgressTests(unittest.TestCase):
    def test_test_server_reports_stages_and_preserves_result(self):
        server = Server("progress-server", "Progress test", "http", "example.com", 80)
        connection = mock.Mock()
        connection.port = 12345
        stages = []
        with mock.patch("arena_proxy.engine.connect_server", return_value=connection), mock.patch(
            "arena_proxy.engine.request_through_proxy", return_value=(204, 12, 0)
        ):
            result = test_server(server, Settings(), mock.Mock(), stages.append)
        self.assertTrue(result.ok)
        self.assertEqual(result.http_status, 204)
        self.assertEqual(stages, ["connecting", "requesting", "checking"])
        connection.close.assert_called_once_with()


class _TargetHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(204)
        self.end_headers()

    def log_message(self, *_args):
        pass


class _ConnectProxyHandler(socketserver.BaseRequestHandler):
    def handle(self):
        upstream = None
        try:
            data = b""
            while b"\r\n\r\n" not in data:
                data += self.request.recv(4096)
            first = data.split(b"\r\n", 1)[0].decode()
            authority = first.split()[1]
            host, port = authority.rsplit(":", 1)
            upstream = socket.create_connection((host.strip("[]"), int(port)), timeout=5)
            self.request.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
            while True:
                readable, _, _ = select.select([self.request, upstream], [], [], 2)
                if not readable:
                    return
                for source in readable:
                    destination = upstream if source is self.request else self.request
                    chunk = source.recv(65536)
                    if not chunk:
                        return
                    destination.sendall(chunk)
        except OSError:
            return
        finally:
            if upstream is not None:
                upstream.close()


class _ConnectProxy(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


class BrowserBridgeTests(unittest.TestCase):
    def test_browser_bridge_is_reused_and_closed_with_connection(self):
        server = Server("bridge-test", "Bridge test", "http", "example.com", 8080)
        classic = mock.Mock()
        classic._httpd = object()
        classic.traffic = mock.Mock()
        connection = ProxyConnection(server, 12345, classic=classic)
        with mock.patch("arena_proxy.engine.HttpProxyBridge") as bridge_type:
            bridge = bridge_type.return_value
            bridge.proxy_url = "http://127.0.0.1:4321"
            self.assertEqual(connection.browser_proxy_url(), bridge.proxy_url)
            self.assertEqual(connection.browser_proxy_url(), bridge.proxy_url)
            bridge_type.assert_called_once_with(12345)
            bridge.__enter__.assert_called_once_with()
            connection.close()
            bridge.close.assert_called_once_with()
            classic.close.assert_called_once_with()
            classic.traffic.close.assert_called_once_with()


class TunnelTests(unittest.TestCase):
    def test_classic_tunnel_carries_http_connect_traffic(self):
        target = ThreadingHTTPServer(("127.0.0.1", 0), _TargetHandler)
        proxy = _ConnectProxy(("127.0.0.1", 0), _ConnectProxyHandler)
        threads = [
            threading.Thread(target=target.serve_forever, daemon=True),
            threading.Thread(target=proxy.serve_forever, daemon=True),
        ]
        for thread in threads:
            thread.start()
        try:
            proxy_url = "http://127.0.0.1:%d" % proxy.server_address[1]
            server = Server("test", "local test", "http", "127.0.0.1", proxy.server_address[1], link=proxy_url)
            with ClassicTunnel(server) as tunnel:
                status, _elapsed, _size = request_through_proxy(
                    tunnel.port,
                    "http://127.0.0.1:%d/generate_204" % target.server_address[1],
                    timeout=5,
                )
                traffic = tunnel.traffic.snapshot(active=True)
                self.assertGreater(traffic["uplink"], 0)
                self.assertGreater(traffic["downlink"], 0)
                self.assertEqual(len(traffic["events"]), 1)
                self.assertTrue(
                    traffic["events"][0]["destination"].endswith(
                        ":%d" % target.server_address[1]
                    )
                )
                with HttpProxyBridge(tunnel.port) as bridge:
                    connected = http.client.HTTPConnection("127.0.0.1", bridge.port, timeout=5)
                    connected.set_tunnel("127.0.0.1", target.server_address[1])
                    connected.request("GET", "/generate_204")
                    response = connected.getresponse()
                    self.assertEqual(response.status, 204)
                    response.read()
                    connected.close()

                    plain = http.client.HTTPConnection("127.0.0.1", bridge.port, timeout=5)
                    plain.request(
                        "GET",
                        "http://127.0.0.1:%d/generate_204" % target.server_address[1],
                    )
                    response = plain.getresponse()
                    self.assertEqual(response.status, 204)
                    response.read()
                    plain.close()
            self.assertEqual(status, 204)
        finally:
            proxy.shutdown()
            target.shutdown()
            proxy.server_close()
            target.server_close()

    def test_classic_tunnel_accepts_a_domain_destination(self):
        received = []

        class DomainProxyHandler(socketserver.BaseRequestHandler):
            def handle(self):
                data = b""
                while b"\r\n\r\n" not in data:
                    chunk = self.request.recv(4096)
                    if not chunk:
                        return
                    data += chunk
                received.append(data)
                self.request.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                data = b""
                while b"\r\n\r\n" not in data:
                    chunk = self.request.recv(4096)
                    if not chunk:
                        return
                    data += chunk
                received.append(data)
                self.request.sendall(
                    b"HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                )

        class DomainProxy(socketserver.ThreadingTCPServer):
            allow_reuse_address = True
            daemon_threads = True

        proxy = DomainProxy(("127.0.0.1", 0), DomainProxyHandler)
        thread = threading.Thread(target=proxy.serve_forever, daemon=True)
        thread.start()
        proxy_url = "http://127.0.0.1:%d" % proxy.server_address[1]
        server = Server(
            "domain-test",
            "Domain test",
            "http",
            "127.0.0.1",
            proxy.server_address[1],
            link=proxy_url,
        )
        try:
            with ClassicTunnel(server) as tunnel:
                status, _elapsed, _size = request_through_proxy(
                    tunnel.port,
                    "http://example.com/generate_204",
                    timeout=3,
                )
            self.assertEqual(status, 204)
            self.assertIn(b"CONNECT example.com:80 ", received[0])
            self.assertIn(b"GET /generate_204 ", received[1])
        finally:
            proxy.shutdown()
            proxy.server_close()
            thread.join(timeout=3)


if __name__ == "__main__":
    unittest.main()
