"""Static regression checks for the Windows Arena proxy helper.

These checks validate file structure and safety guards; they do not execute
Windows batch or PowerShell code.
"""
from __future__ import annotations

import re
import unittest
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "Arena-Chrome-Proxy.bat"


class ArenaProxyBatchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.raw = SCRIPT.read_bytes()
        cls.text = cls.raw.decode("utf-8").replace("\r\n", "\n")

    def test_windows_crlf_and_clean_line_endings(self) -> None:
        self.assertEqual(self.raw.count(b"\n"), self.raw.count(b"\r\n"))
        self.assertTrue(
            all(not line.endswith((b" ", b"\t")) for line in self.raw.split(b"\r\n"))
        )

    def test_version_and_original_arena_ai_proxy_are_preserved(self) -> None:
        self.assertEqual(self.text.count("v3.2"), 3)
        self.assertEqual(self.text.count("Use /breakout-check to run that check"), 1)
        self.assertIn('set "TARGET_URL=https://arena.ai/"', self.text)
        self.assertIn('--proxy-server="%PROXY%"', self.text)
        self.assertIn('network.proxy.type", 1', self.text)
        self.assertIn('network.proxy.socks_version", 5', self.text)

    def test_menu_is_before_curl_setup(self) -> None:
        menu = self.text.index("\n:MENU\n")
        prepare_curl = self.text.index("\n:PREPARE_CURL\n")
        curl_setup = self.text.index("rem ---------------- Find or download curl ----------------")
        self.assertLess(menu, prepare_curl)
        self.assertLess(prepare_curl, curl_setup)
        self.assertIn('set /p "CHOICE=Choose [1-6]', self.text[menu:prepare_curl])

    def test_exit_and_diagnostics_do_not_require_browser_or_curl(self) -> None:
        menu = self.text.index("\n:MENU\n")
        prepare_curl = self.text.index("\n:PREPARE_CURL\n")
        menu_block = self.text[menu:prepare_curl]
        self.assertLess(menu_block.index('if "!CHOICE!"=="5" exit /b 0'), menu_block.index("goto NO_BROWSER"))
        self.assertLess(menu_block.index('if "!CHOICE!"=="6" goto BREAKOUT_CHECK'), menu_block.index("goto NO_BROWSER"))
        self.assertIn("if defined DIAG_EARLY goto BREAKOUT_CHECK", self.text)
        self.assertLess(
            self.text.index('if defined DIAG_EARLY goto BREAKOUT_CHECK'),
            self.text.index("rem ---------------- Detect installed browsers ----------------"),
        )

    def test_game_check_is_direct_and_does_not_route_game_traffic(self) -> None:
        start = self.text.index("\n:BREAKOUT_CHECK\n")
        end = self.text.index("\n:INSTANT\n", start)
        block = self.text[start:end]
        self.assertIn("[Net.HttpWebRequest]::Create", block)
        self.assertIn("$req.Proxy=$null", block)
        self.assertIn("arenabreakoutinfinite.com", block)
        self.assertIn("store.steampowered.com", block)
        self.assertNotIn("CURL_EXE", block)
        self.assertNotIn("--proxy-server", block)
        self.assertIn("does not test game login/match servers", block)
        self.assertIn("does not route game traffic", self.text)

    def test_proxy_parser_rejects_invalid_and_non_public_ipv4(self) -> None:
        start = self.text.index("function Parse-Proxies($text, $proto) {")
        end = self.text.index("\nfunction Download-List", start)
        parser = self.text[start:end]
        self.assertIn("$a -gt 255", parser)
        self.assertIn("$a -eq 127", parser)
        self.assertIn("$a -eq 10", parser)
        self.assertIn("$a -eq 169 -and $b -eq 254", parser)
        self.assertIn("$a -eq 172 -and $b -ge 16 -and $b -le 31", parser)
        self.assertIn("$a -eq 192", parser)
        self.assertIn("$address = $a.ToString()", parser)

    def test_generated_finder_cannot_fall_back_to_a_stale_file(self) -> None:
        start = self.text.index("rem --- Extract the embedded PowerShell code")
        end = self.text.index('"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%"', start)
        setup = self.text[start:end]
        self.assertIn('if exist "%PS1FILE%" del "%PS1FILE%"', setup)
        self.assertIn('if exist "%PS1FILE%" goto PS1_FAILED', setup)
        self.assertIn('if errorlevel 1 goto PS1_FAILED', setup)

    def test_bypass_is_only_used_for_generated_script_file(self) -> None:
        matches = [line for line in self.text.splitlines() if "ExecutionPolicy Bypass" in line]
        self.assertEqual(len(matches), 1)
        self.assertIn('-File "%PS1FILE%"', matches[0])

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
