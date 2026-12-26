import base64
import unittest
from unittest import mock

from arena_proxy.discovery import (
    DiscoverySource,
    _download,
    _parse_classic_text,
    _parse_share_text,
    discover_servers,
)
from arena_proxy.http_client import mirror_urls


VALID_TROJAN = "trojan://secret@example.com:443?security=tls&sni=example.com"


class _Response:
    def __init__(self, body):
        self.body = body

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return False

    def read(self, _limit):
        return self.body


class DiscoveryTests(unittest.TestCase):
    def test_classic_bare_rows_are_checked_and_private_rows_are_rejected(self):
        servers, skipped = _parse_classic_text(
            "1.2.3.4:8080\n127.0.0.1:8080\nshadowtls://unsupported",
            "http",
        )
        self.assertEqual(len(servers), 1)
        self.assertEqual(servers[0].address, "1.2.3.4")
        self.assertEqual(servers[0].kind, "http")
        self.assertGreaterEqual(skipped, 2)

    def test_share_base64_uses_the_existing_whitelist(self):
        encoded = base64.b64encode(VALID_TROJAN.encode()).decode()
        servers, skipped = _parse_share_text(encoded)
        self.assertEqual(len(servers), 1)
        self.assertEqual(servers[0].kind, "xray")
        self.assertEqual(skipped, 0)
        servers, skipped = _parse_share_text(
            VALID_TROJAN + "\n" + "trojan://secret@example.com:443?security=tls&ech=!!!"
        )
        self.assertEqual(len(servers), 1)
        self.assertEqual(skipped, 1)

    def test_unsupported_protocols_are_not_presented_as_xray_servers(self):
        servers, skipped = _parse_share_text(
            "shadowtls://unsupported\nnaive://unsupported\namneziawg://unsupported"
        )
        self.assertEqual(servers, [])
        self.assertGreater(skipped, 0)

    def test_raw_github_mirrors_are_generated_and_used_on_failure(self):
        url = "https://raw.githubusercontent.com/owner/repo/main/proxies.txt"
        self.assertEqual(
            mirror_urls(url),
            (
                "https://cdn.jsdelivr.net/gh/owner/repo@main/proxies.txt",
                "https://fastly.jsdelivr.net/gh/owner/repo@main/proxies.txt",
                "https://gcore.jsdelivr.net/gh/owner/repo@main/proxies.txt",
            ),
        )
        requested = []

        def fake_urlopen(request, timeout):
            requested.append(request.full_url)
            if request.full_url.startswith("https://cdn.jsdelivr.net/"):
                return _Response(b"1.2.3.4:8080\n")
            raise OSError("blocked")

        with mock.patch("arena_proxy.discovery.urlopen", side_effect=fake_urlopen):
            text = _download(DiscoverySource(url, "http"), timeout=1)
        self.assertEqual(text, "1.2.3.4:8080\n")
        self.assertTrue(any("jsdelivr.net" in item for item in requested))

    def test_parallel_discovery_deduplicates_and_keeps_partial_results(self):
        sources = [
            DiscoverySource("https://example.com/classic", "http"),
            DiscoverySource("https://example.com/classic-copy", "http"),
            DiscoverySource("https://example.com/share", "xray", share=True),
            DiscoverySource("https://example.com/unavailable", "http"),
        ]

        def fake_urlopen(request, timeout):
            url = request.full_url
            if url.endswith("unavailable"):
                raise OSError("offline")
            if url.endswith("share"):
                return _Response(VALID_TROJAN.encode())
            return _Response(b"1.2.3.4:8080\n")

        with mock.patch("arena_proxy.discovery.urlopen", side_effect=fake_urlopen):
            result = discover_servers(sources=sources, max_workers=2)
        self.assertEqual(result.downloaded, 3)
        self.assertEqual(len(result.errors), 1)
        self.assertEqual(len(result.servers), 2)
        self.assertEqual({server.kind for server in result.servers}, {"http", "xray"})


if __name__ == "__main__":
    unittest.main()
