"""Static checks for the standalone Windows connection helper.

These tests inspect the batch file; they do not execute Windows commands.
"""
from __future__ import annotations

import re
import unittest
from collections import Counter
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "Arena-Connection-Helper.bat"


class ArenaConnectionHelperTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.raw = SCRIPT.read_bytes()
        cls.text = cls.raw.decode("utf-8").replace("\r\n", "\n")

    def test_windows_line_endings_and_no_trailing_whitespace(self) -> None:
        self.assertEqual(self.raw.count(b"\n"), self.raw.count(b"\r\n"))
        self.assertTrue(
            all(not line.endswith((b" ", b"\t")) for line in self.raw.split(b"\r\n"))
        )

    def test_official_steam_listing_is_available(self) -> None:
        self.assertIn(
            "https://store.steampowered.com/app/2073620/Arena_Breakout_Infinite/",
            self.text,
        )
        self.assertIn("goto OPEN_STEAM", self.text)

    def test_dns_diagnostic_compares_default_and_two_public_resolvers(self) -> None:
        for name in (
            "arenabreakoutinfinite.com",
            "www.arenabreakoutinfinite.com",
            "store.steampowered.com",
        ):
            self.assertIn(name, self.text)
        self.assertIn("Windows default", self.text)
        self.assertIn("Cloudflare", self.text)
        self.assertIn("1.1.1.1", self.text)
        self.assertIn("Google", self.text)
        self.assertIn("8.8.8.8", self.text)
        self.assertIn("Resolve-DnsName", self.text)

    def test_dns_changes_are_confirmed_backed_up_and_restorable(self) -> None:
        for value in (
            "fltmc.exe",
            "Type YES",
            "Get-NetAdapter -Physical",
            "Get-DnsClientServerAddress",
            "Set-DnsClientServerAddress",
            "dns-backup.json",
            "WasStatic",
            "-ResetServerAddresses",
            "Remove-Item -LiteralPath $backup -Force",
        ):
            self.assertIn(value, self.text)
        self.assertIn("DNS_SERVERS=1.1.1.1,1.0.0.1", self.text)
        self.assertIn("DNS_SERVERS=8.8.8.8,8.8.4.4", self.text)

    def test_helper_does_not_proxy_or_change_routing_or_public_ip(self) -> None:
        for warning in (
            "do not",
            "change your public IP/location",
            "proxy game traffic",
            "regional availability",
        ):
            self.assertIn(warning.lower(), self.text.lower())
        self.assertIn("echo change your public IP/location", self.text)
        self.assertIn("echo regional availability", self.text)
        for forbidden in ("--proxy-server", "netsh winhttp", "route add", "openvpn", "wireguard"):
            self.assertNotIn(forbidden, self.text.lower())

    def test_batch_labels_are_unique_and_gotos_resolve(self) -> None:
        labels = re.findall(r"(?im)^:([A-Za-z0-9_.-]+)\s*$", self.text)
        counts = Counter(label.lower() for label in labels)
        self.assertFalse({label: count for label, count in counts.items() if count > 1})
        refs = re.findall(r"(?im)^\s*goto\s+:?([A-Za-z0-9_.-]+)", self.text)
        known = set(counts)
        unresolved = [ref for ref in refs if ref.lower() != "eof" and ref.lower() not in known]
        self.assertEqual(unresolved, [])


if __name__ == "__main__":
    unittest.main()
