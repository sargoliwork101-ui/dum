import tempfile
import unittest
from pathlib import Path
from unittest import mock

from arena_proxy.engine import Browser, EngineError, launch_browser
from arena_proxy.system_proxy import (
    GnomeSystemProxyBackend,
    SystemProxyManager,
    SystemProxyUnavailable,
    WindowsSystemProxyBackend,
)


class _FakeRegistryKey:
    def __init__(self, values):
        self.values = values

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return False


class _FakeWinreg:
    HKEY_CURRENT_USER = object()
    KEY_READ = 1
    KEY_WRITE = 2
    REG_SZ = 1
    REG_DWORD = 4

    def __init__(self, values):
        self.values = values

    def OpenKey(self, *_args):
        return _FakeRegistryKey(self.values)

    def CreateKeyEx(self, *_args):
        return _FakeRegistryKey(self.values)

    @staticmethod
    def QueryValueEx(key, name):
        if name not in key.values:
            raise FileNotFoundError(name)
        kind, data = key.values[name]
        # winreg returns (value, type), while the backend stores (type, value).
        return data, kind

    @staticmethod
    def SetValueEx(key, name, _reserved, kind, data):
        key.values[name] = (kind, data)

    @staticmethod
    def DeleteValue(key, name):
        if name not in key.values:
            raise FileNotFoundError(name)
        del key.values[name]


class FakeBackend:
    def __init__(self):
        self.original = {"mode": "direct"}
        self.applied = []
        self.restored = []

    def snapshot(self):
        return dict(self.original)

    def apply(self, proxy_url, socks_url=None):
        self.applied.append((proxy_url, socks_url))
        self.original = {"mode": "manual", "proxy": proxy_url, "socks": socks_url}

    def restore(self, snapshot):
        self.restored.append(dict(snapshot))
        self.original = dict(snapshot)


class WindowsBackendTests(unittest.TestCase):
    def test_apply_and_restore_preserve_the_original_registry_values(self):
        registry = _FakeWinreg({
            "ProxyEnable": (_FakeWinreg.REG_DWORD, 0),
            "ProxyServer": (_FakeWinreg.REG_SZ, "old-proxy:8080"),
            "ProxyOverride": (_FakeWinreg.REG_SZ, "example.com"),
            "AutoConfigURL": (_FakeWinreg.REG_SZ, "http://pac.example/proxy.pac"),
            "AutoDetect": (_FakeWinreg.REG_DWORD, 1),
        })
        backend = WindowsSystemProxyBackend()
        with mock.patch.object(backend, "_winreg", return_value=registry), mock.patch.object(
            backend, "_notify_windows"
        ):
            original = backend.snapshot()
            backend.apply("http://127.0.0.1:4321", "socks5://127.0.0.1:1234")
            self.assertEqual(registry.values["ProxyEnable"], (_FakeWinreg.REG_DWORD, 1))
            self.assertEqual(registry.values["ProxyServer"], (_FakeWinreg.REG_SZ, "127.0.0.1:4321"))
            self.assertIn("example.com", registry.values["ProxyOverride"][1])
            self.assertIn("127.0.0.1", registry.values["ProxyOverride"][1])
            self.assertEqual(registry.values["AutoConfigURL"], (_FakeWinreg.REG_SZ, ""))
            self.assertEqual(registry.values["AutoDetect"], (_FakeWinreg.REG_DWORD, 0))
            backend.restore(original)
        self.assertEqual(registry.values, original)

    def test_restore_removes_values_that_were_initially_missing(self):
        registry = _FakeWinreg({})
        backend = WindowsSystemProxyBackend()
        with mock.patch.object(backend, "_winreg", return_value=registry), mock.patch.object(
            backend, "_notify_windows"
        ):
            original = backend.snapshot()
            backend.apply("http://127.0.0.1:4321")
            self.assertTrue(registry.values)
            backend.restore(original)
        self.assertEqual(registry.values, {})


class GnomeBackendTests(unittest.TestCase):
    def test_missing_gsettings_is_reported_as_unavailable(self):
        backend = GnomeSystemProxyBackend()
        with mock.patch("arena_proxy.system_proxy.shutil.which", return_value=None):
            with self.assertRaises(SystemProxyUnavailable):
                backend.snapshot()

    def test_typed_empty_host_list_round_trips(self):
        backend = GnomeSystemProxyBackend()
        with mock.patch.object(backend, "_run", return_value="@as []"):
            self.assertEqual(backend._get(backend._ROOT, "ignore-hosts"), [])
        self.assertEqual(backend._format([]), "@as []")
        self.assertEqual(backend._format(["localhost"]), "['localhost']")


class SystemProxyManagerTests(unittest.TestCase):
    def test_switch_uses_tokens_and_restores_original_once(self):
        backend = FakeBackend()
        manager = SystemProxyManager(backend=backend)
        try:
            first = manager.activate("socks5://127.0.0.1:12345")
            first_url = manager.proxy_url
            self.assertTrue(manager.active)
            self.assertTrue(first_url.startswith("http://127.0.0.1:"))
            second = manager.activate("socks5://127.0.0.1:12346")
            self.assertNotEqual(first, second)
            self.assertNotEqual(first_url, manager.proxy_url)

            # Closing the old connection must not undo the new activation.
            manager.restore(first)
            self.assertEqual(backend.restored, [])
            self.assertTrue(manager.active)

            manager.restore(second)
            self.assertEqual(backend.restored, [{"mode": "direct"}])
            self.assertFalse(manager.active)
            self.assertIsNone(manager.proxy_url)
        finally:
            manager.close()

    def test_active_proxy_can_be_retried_without_new_snapshot(self):
        backend = FakeBackend()
        manager = SystemProxyManager(backend=backend)
        token = manager.activate("socks5://127.0.0.1:12345")
        self.assertEqual(manager.activate("socks5://127.0.0.1:12345"), token)
        self.assertEqual(backend.applied, [(manager.proxy_url, "socks5://127.0.0.1:12345")])
        manager.restore(token)
        self.assertEqual(backend.restored, [{"mode": "direct"}])
        manager.close()

    def test_failed_switch_restores_the_previous_proxy_settings(self):
        class SwitchBackend(FakeBackend):
            def __init__(self):
                super().__init__()
                self.apply_count = 0

            def apply(self, proxy_url, socks_url=None):
                self.apply_count += 1
                self.applied.append((proxy_url, socks_url))
                self.original = {"mode": "manual", "proxy": proxy_url}
                if self.apply_count == 2:
                    raise EngineError("switch failed")

        backend = SwitchBackend()
        manager = SystemProxyManager(backend=backend)
        first = manager.activate("socks5://127.0.0.1:12345")
        old_url = manager.proxy_url
        with self.assertRaises(EngineError):
            manager.activate("socks5://127.0.0.1:12346")
        self.assertEqual(backend.original, {"mode": "manual", "proxy": old_url})
        self.assertTrue(manager.active)
        self.assertEqual(manager.proxy_url, old_url)
        manager.restore(first)
        self.assertEqual(backend.original, {"mode": "direct"})
        manager.close()

    def test_failed_restore_can_be_retried_by_close(self):
        class TemporaryRestoreFailure(FakeBackend):
            def __init__(self):
                super().__init__()
                self.attempts = 0

            def apply(self, proxy_url, socks_url=None):
                raise EngineError("denied")

            def restore(self, snapshot):
                self.attempts += 1
                if self.attempts == 1:
                    raise EngineError("temporary")
                super().restore(snapshot)

        backend = TemporaryRestoreFailure()
        manager = SystemProxyManager(backend=backend)
        with self.assertRaises(EngineError):
            manager.activate("socks5://127.0.0.1:12345")
        self.assertEqual(backend.attempts, 1)
        manager.close()
        self.assertEqual(backend.attempts, 2)
        self.assertEqual(backend.restored, [{"mode": "direct"}])

    def test_failed_first_activation_restores_snapshot(self):
        class FailingBackend(FakeBackend):
            def apply(self, proxy_url, socks_url=None):
                raise EngineError("denied")

        backend = FailingBackend()
        manager = SystemProxyManager(backend=backend)
        with self.assertRaises(EngineError):
            manager.activate("socks5://127.0.0.1:12345")
        self.assertFalse(manager.active)
        self.assertIsNone(manager.proxy_url)
        self.assertEqual(backend.restored, [{"mode": "direct"}])
        manager.close()


class BrowserLaunchTests(unittest.TestCase):
    def test_chromium_uses_clean_profile_without_proxy_override(self):
        with tempfile.TemporaryDirectory() as directory, mock.patch(
            "arena_proxy.engine.subprocess.Popen"
        ) as popen:
            browser = Browser("Chrome", "/fake/chrome", "chromium")
            launch_browser(browser, "socks5://127.0.0.1:12345", "https://example.com", Path(directory))
            command = popen.call_args[0][0]
            self.assertFalse(any(arg.startswith("--proxy-server") for arg in command))
            self.assertIn("--disable-extensions", command)
            profile_arg = next(arg for arg in command if arg.startswith("--user-data-dir="))
            profile = Path(profile_arg.split("=", 1)[1])
            self.assertEqual(profile.parent, Path(directory))
            self.assertNotEqual(profile, Path(directory))

    def test_firefox_uses_system_proxy_and_disables_extensions(self):
        with tempfile.TemporaryDirectory() as directory, mock.patch(
            "arena_proxy.engine.subprocess.Popen"
        ) as popen:
            browser = Browser("Firefox", "/fake/firefox", "firefox")
            launch_browser(browser, "socks5://127.0.0.1:12345", "https://example.com", Path(directory))
            command = popen.call_args[0][0]
            profile = Path(command[2])
            preferences = (profile / "user.js").read_text(encoding="utf-8")
            self.assertIn('user_pref("network.proxy.type", 5);', preferences)
            self.assertIn('user_pref("extensions.enabled", false);', preferences)
            self.assertNotIn("network.proxy.socks_port", preferences)

    def test_chromium_browser_only_mode_uses_the_http_bridge(self):
        with tempfile.TemporaryDirectory() as directory, mock.patch(
            "arena_proxy.engine.subprocess.Popen"
        ) as popen:
            browser = Browser("Chrome", "/fake/chrome", "chromium")
            launch_browser(
                browser,
                "http://127.0.0.1:4321",
                "https://example.com",
                Path(directory),
                browser_proxy=True,
            )
            command = popen.call_args[0][0]
            self.assertIn("--proxy-server=http://127.0.0.1:4321", command)

    def test_firefox_browser_only_mode_uses_http_and_https_bridge(self):
        with tempfile.TemporaryDirectory() as directory, mock.patch(
            "arena_proxy.engine.subprocess.Popen"
        ):
            browser = Browser("Firefox", "/fake/firefox", "firefox")
            launch_browser(
                browser,
                "http://127.0.0.1:4321",
                "https://example.com",
                Path(directory),
                browser_proxy=True,
            )
            profiles = list(Path(directory).iterdir())
            self.assertEqual(len(profiles), 1)
            preferences = (profiles[0] / "user.js").read_text(encoding="utf-8")
            self.assertIn('user_pref("network.proxy.type", 1);', preferences)
            self.assertIn('user_pref("network.proxy.http", "127.0.0.1");', preferences)
            self.assertIn('user_pref("network.proxy.http_port", 4321);', preferences)
            self.assertIn('user_pref("network.proxy.ssl_port", 4321);', preferences)


if __name__ == "__main__":
    unittest.main()
