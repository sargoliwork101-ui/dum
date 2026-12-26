import tempfile
import threading
import unittest
from pathlib import Path
from unittest import mock

from arena_proxy.engine import connect_server
from arena_proxy.models import Server, Settings
from arena_proxy.runtime import RuntimeClosed, RuntimeRegistry, use_runtime
from arena_proxy.xray import XrayManager


class RuntimeRegistryTests(unittest.TestCase):
    def test_close_all_closes_every_resource_and_rejects_late_resources(self):
        registry = RuntimeRegistry()
        first = mock.Mock()
        second = mock.Mock()
        registry.register(first)
        registry.register(second)

        registry.close_all()

        first.close.assert_called_once_with()
        second.close.assert_called_once_with()
        late = mock.Mock()
        with self.assertRaises(RuntimeClosed):
            registry.register(late)
        late.close.assert_called_once_with()
        registry.close_all()
        first.close.assert_called_once_with()
        second.close.assert_called_once_with()

    def test_classic_tunnel_starting_during_shutdown_is_closed(self):
        registry = RuntimeRegistry()
        entered = threading.Event()
        release = threading.Event()
        tunnel = mock.MagicMock()
        tunnel.port = 12345
        tunnel.__enter__.side_effect = lambda: (entered.set(), release.wait(2), tunnel)[-1]
        server = Server(
            "pending-runtime",
            "Pending runtime",
            "http",
            "127.0.0.1",
            1,
            link="http://127.0.0.1:1",
        )
        errors = []

        def connect():
            try:
                with use_runtime(registry):
                    connect_server(server, Settings(), mock.Mock())
            except Exception as exc:  # the test asserts the shutdown error type
                errors.append(exc)

        with mock.patch("arena_proxy.engine.ClassicTunnel", return_value=tunnel):
            thread = threading.Thread(target=connect)
            thread.start()
            try:
                self.assertTrue(entered.wait(2))
                registry.close_all()
                release.set()
                thread.join(timeout=3)
            finally:
                release.set()
                thread.join(timeout=3)

        self.assertFalse(thread.is_alive())
        self.assertEqual(len(errors), 1)
        self.assertIsInstance(errors[0], RuntimeClosed)
        tunnel.close.assert_called_once_with()

    def test_xray_process_starting_during_shutdown_is_stopped(self):
        registry = RuntimeRegistry()
        stopped = False
        process = mock.Mock()
        process.pid = 1234

        def poll():
            return 0 if stopped else None

        def terminate():
            nonlocal stopped
            stopped = True

        process.poll.side_effect = poll
        process.terminate.side_effect = terminate
        process.wait.return_value = 0
        server = Server("xray-runtime", "Xray runtime", "xray", "example.com", 443)

        with tempfile.TemporaryDirectory() as directory:
            manager = XrayManager(Path(directory), Settings())
            manager.ensure = mock.Mock(return_value=Path("/fake/xray"))
            manager.validate = mock.Mock()
            manager._write_config = mock.Mock(return_value=Path(directory) / "config.json")

            def close_during_connect(*_args, **_kwargs):
                registry.close_all()
                raise OSError("shutdown")

            with mock.patch("arena_proxy.xray.subprocess.Popen", return_value=process), mock.patch(
                "arena_proxy.xray.free_port", side_effect=[12345, 12346]
            ), mock.patch(
                "arena_proxy.xray.socket.create_connection", side_effect=close_during_connect
            ):
                with use_runtime(registry):
                    with self.assertRaises(RuntimeClosed):
                        manager.start(server)

        self.assertTrue(stopped)
        process.terminate.assert_called_once_with()
        self.assertTrue(registry.closed)

    def test_classic_connection_is_closed_by_its_runtime_registry(self):
        registry = RuntimeRegistry()
        server = Server(
            "runtime-test",
            "Runtime test",
            "http",
            "127.0.0.1",
            1,
            link="http://127.0.0.1:1",
        )
        try:
            with use_runtime(registry):
                connection = connect_server(server, Settings(), mock.Mock())
            self.assertIsNotNone(connection.classic._httpd)
            registry.close_all()
            self.assertIsNone(connection.classic._httpd)
            self.assertFalse(connection.is_alive)
        finally:
            registry.close_all()


if __name__ == "__main__":
    unittest.main()
