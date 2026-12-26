import tempfile
import unittest
from pathlib import Path
from unittest import mock

from arena_proxy.browser import Browser
from arena_proxy.gui import ArenaProxyApp
from arena_proxy.models import Server, Settings
from arena_proxy.runtime import RuntimeRegistry


class GuiConnectionTests(unittest.TestCase):
    def make_app(self):
        # Build only the state used by the connection methods.  This keeps the
        # tests deterministic and does not require a display server for Tk.
        app = ArenaProxyApp.__new__(ArenaProxyApp)
        app._closing = False
        app.busy = False
        app.current = None
        app.current_url = ""
        app._current_target = "system"
        app._requested_target = "system"
        app.connection_target_var = mock.Mock()
        app._system_proxy_token = None
        app._system_proxy_error = None
        app._open_after_connect = False
        app._connection_generation = 0
        app.system_proxy = mock.Mock()
        app.system_proxy.activate.return_value = 1
        app.settings = Settings()
        app.proxy_var = mock.Mock()
        app.status_var = mock.Mock()
        app._set_busy = mock.Mock()
        app._refresh_dashboard = mock.Mock()
        app.append_log = mock.Mock()
        return app

    def connection(self):
        server = Server("gui-test", "GUI test", "http", "example.com", 8080)
        connection = mock.Mock()
        connection.server = server
        connection.is_alive = True
        connection.proxy_url = "socks5://127.0.0.1:12345"
        connection.browser_proxy_url.return_value = "http://127.0.0.1:4321"
        return connection

    def test_browser_destination_skips_system_proxy_and_requests_browser(self):
        app = self.make_app()
        connection = self.connection()
        app.open_browser = mock.Mock()
        app._connection_ready(connection, target="browser")
        app.system_proxy.activate.assert_not_called()
        self.assertIs(app.current, connection)
        self.assertEqual(app._current_target, "browser")
        app.open_browser.assert_called_once_with()

    def test_system_destination_keeps_system_proxy_without_auto_open(self):
        app = self.make_app()
        connection = self.connection()
        app.open_browser = mock.Mock()
        app._connection_ready(connection, target="system")
        app.system_proxy.activate.assert_called_once_with(connection.proxy_url)
        self.assertEqual(app._current_target, "system")
        app.open_browser.assert_not_called()

    def test_open_browser_uses_picker_and_private_bridge_in_browser_mode(self):
        app = self.make_app()
        connection = self.connection()
        app.current = connection
        app._current_target = "browser"
        browser = Browser("Firefox", "/fake/firefox", "firefox")
        app._choose_browser = mock.Mock(return_value=browser)
        with tempfile.TemporaryDirectory() as directory, mock.patch(
            "arena_proxy.gui.find_browsers", return_value=[browser]
        ), mock.patch("arena_proxy.gui.launch_browser") as launch, mock.patch(
            "arena_proxy.gui.app_data_dir", return_value=Path(directory)
        ):
            app.open_browser()
        app._choose_browser.assert_called_once_with([browser])
        app.system_proxy.activate.assert_not_called()
        connection.browser_proxy_url.assert_called_once_with()
        self.assertIs(launch.call_args[0][0], browser)
        self.assertEqual(launch.call_args[0][1], "http://127.0.0.1:4321")
        self.assertTrue(launch.call_args[1]["browser_proxy"])

    def test_close_stops_active_and_background_runtime_tunnels(self):
        app = self.make_app()
        app.root = mock.Mock()
        app._runtime = RuntimeRegistry()
        active = self.connection()
        background = mock.Mock()
        app.current = active
        app._runtime.register(background)

        app.on_close()

        active.close.assert_called_once_with()
        background.close.assert_called_once_with()
        app.root.destroy.assert_called_once_with()

    def test_cancelling_browser_picker_does_not_open_or_change_proxy(self):
        app = self.make_app()
        app.current = self.connection()
        app._current_target = "system"
        browser = Browser("Google Chrome", "/fake/chrome", "chromium")
        app._choose_browser = mock.Mock(return_value=None)
        with mock.patch("arena_proxy.gui.find_browsers", return_value=[browser]), mock.patch(
            "arena_proxy.gui.launch_browser"
        ) as launch:
            app.open_browser()
        launch.assert_not_called()
        app.system_proxy.activate.assert_not_called()


if __name__ == "__main__":
    unittest.main()
