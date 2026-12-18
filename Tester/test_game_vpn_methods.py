from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
BAT = ROOT / "Game-VPN-Location" / "Game-VPN-Location.bat"


class GameVpnMethodMenuTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = BAT.read_text(encoding="utf-8")

    def test_menu_includes_all_researched_method_families(self):
        expected = [
            "OpenVPN Community",
            "L2TP/IPsec",
            "SoftEther VPN Gate",
            "VPN Gate SSTP",
            "WireGuard provider config",
            "Self-hosted WireGuard on a VPS",
            "Proton VPN",
            "NordVPN / NordLynx",
            "Mudfish",
            "ExitLag",
            "Tailscale Exit Node",
            "Cloudflare WARP",
        ]
        for name in expected:
            with self.subTest(name=name):
                self.assertIn(name, self.text)

    def test_external_choices_open_official_pages_or_installed_apps(self):
        self.assertIn("function Open-ExternalConnectionMethod", self.text)
        self.assertIn("Start-Process -FilePath $method.Url", self.text)
        self.assertIn("Start-Process -FilePath $exe[0]", self.text)
        self.assertIn("https://www.vpngate.net/en/howto_softether.aspx", self.text)
        self.assertIn("https://www.vpngate.net/en/howto_sstp.aspx", self.text)

    def test_external_methods_are_not_misrepresented_as_using_selected_relay(self):
        self.assertIn("it does not use the VPN Gate relay selected by this BAT", self.text)
        self.assertIn("cleanup are controlled by that app or its manual setup", self.text)
        self.assertIn("does not change country/IP", self.text)
        self.assertIn("does not offer country selection", self.text)

    def test_only_implemented_vpngate_methods_enter_internal_relay_flow(self):
        self.assertIn("if ($methodChoice -match '^(4|5|6|7|8|9|10|11|12|13)$')", self.text)
        self.assertIn("if ($methodChoice -notmatch '^(1|2|3)$')", self.text)

    def test_external_method_paths_use_valid_x86_environment_variable_syntax(self):
        self.assertNotIn("$env:ProgramFiles(x86)", self.text)
        self.assertIn("${env:ProgramFiles(x86)}", self.text)

    def test_menu_choice_and_fatal_errors_are_logged_and_kept_visible(self):
        self.assertIn("CONNECTION METHOD MENU CHOICE:", self.text)
        self.assertIn("EXTERNAL METHOD HANDLER BEGIN:", self.text)
        self.assertIn("UNHANDLED SCRIPT ERROR:", self.text)
        self.assertIn("The tool encountered an error and will remain open:", self.text)

    def test_openvpn_manifest_versions_are_parsed_as_individual_scalars(self):
        self.assertIn("$_.name -is [string]", self.text)
        self.assertIn("[version]::Parse($versionName)", self.text)
        self.assertIn("Sort-Object -Property SortVersion -Descending", self.text)
        self.assertNotIn("Sort-Object { [version]$_.name }", self.text)

    def test_speed_test_has_hard_short_timeouts_and_small_upload(self):
        self.assertIn("function Measure-Download([string]$Url, [int]$MaxSeconds = 10)", self.text)
        self.assertIn("$request.ReadWriteTimeout = 2500", self.text)
        self.assertIn("$request.Timeout = 15000", self.text)
        self.assertIn("Measure-Upload 256000", self.text)

    def test_windows_line_endings_and_no_trailing_whitespace(self):
        raw = BAT.read_bytes()
        self.assertNotIn(b"\r", raw)
        for line in self.text.splitlines():
            self.assertEqual(line, line.rstrip(), f"Trailing whitespace: {line!r}")


if __name__ == "__main__":
    unittest.main()
