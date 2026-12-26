import io
import tempfile
import unittest
from pathlib import Path
from unittest import mock
from urllib.error import HTTPError

from arena_proxy.engine import test_server
from arena_proxy.http_client import (
    download_bytes,
    download_list_with_mirrors,
    download_to_file,
)
from arena_proxy.models import Settings
from arena_proxy.store import ServerStore


class _Response:
    def __init__(self, body):
        self._body = io.BytesIO(body)

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return False

    def read(self, limit=-1):
        return self._body.read(limit)


def _settings():
    return Settings(
        test_url="https://primary.invalid/",
        fallback_test_urls="https://fallback.invalid/",
        timeout=3,
    )


def _connection():
    connection = mock.Mock()
    connection.port = 12345
    return connection


class ConnectivityRegressionTests(unittest.TestCase):
    def test_successful_primary_does_not_make_extra_fallback_requests(self):
        connection = _connection()
        settings = _settings()
        with mock.patch("arena_proxy.engine.connect_server", return_value=connection), mock.patch(
            "arena_proxy.engine.request_through_proxy", return_value=(204, 10, 0)
        ) as request:
            result = test_server(mock.Mock(), settings, mock.Mock())

        self.assertTrue(result.ok)
        request.assert_called_once()
        self.assertEqual(request.call_args.args[1], settings.test_url)
        connection.close.assert_called_once_with()

    def test_unsuccessful_http_status_uses_fallback(self):
        connection = _connection()
        with mock.patch("arena_proxy.engine.connect_server", return_value=connection), mock.patch(
            "arena_proxy.engine.request_through_proxy",
            side_effect=[(503, 20, 0), (204, 25, 0)],
        ) as request:
            result = test_server(mock.Mock(), _settings(), mock.Mock())

        self.assertTrue(result.ok)
        self.assertEqual(result.http_status, 204)
        self.assertEqual(request.call_count, 2)
        self.assertEqual(
            [call.args[1] for call in request.call_args_list],
            ["https://primary.invalid/", "https://fallback.invalid/"],
        )

    def test_fallback_settings_survive_store_round_trip(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            settings_path = root / "settings.json"
            store = ServerStore(root, settings_path)
            store.settings.fallback_test_urls = [
                "https://one.invalid/",
                "https://two.invalid/",
            ]
            store.save_settings()

            loaded = ServerStore(root, settings_path)
            self.assertEqual(
                loaded.settings.test_url_candidates()[1:],
                ["https://one.invalid/", "https://two.invalid/"],
            )
            self.assertIsInstance(loaded.settings.fallback_test_urls, str)


class DownloadRegressionTests(unittest.TestCase):
    def test_oversized_response_is_not_retried(self):
        opener = mock.Mock(return_value=_Response(b"12345"))
        with self.assertRaises(ValueError):
            download_bytes(
                "https://example.invalid/list.txt",
                max_bytes=4,
                attempts=3,
                opener=opener,
                backoff=0,
            )
        opener.assert_called_once()

    def test_permanent_http_error_is_not_retried(self):
        error = HTTPError("https://example.invalid/list.txt", 404, "not found", None, None)
        opener = mock.Mock(side_effect=error)
        with self.assertRaises(HTTPError):
            download_bytes(
                "https://example.invalid/list.txt",
                attempts=3,
                opener=opener,
                backoff=0,
            )
        opener.assert_called_once()

    def test_failed_download_preserves_existing_destination(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "archive.zip"
            partial = root / "archive.part"
            destination.write_bytes(b"verified")

            with self.assertRaises(OSError):
                download_to_file(
                    "https://example.invalid/archive.zip",
                    destination,
                    attempts=1,
                    opener=mock.Mock(side_effect=OSError("offline")),
                    partial_path=partial,
                )

            self.assertEqual(destination.read_bytes(), b"verified")
            self.assertFalse(partial.exists())

    def test_empty_direct_list_uses_mirror(self):
        raw_url = "https://raw.githubusercontent.com/owner/repo/main/list.txt"

        def fake_urlopen(request, timeout):
            if request.full_url == raw_url:
                return _Response(b" \n")
            if request.full_url.startswith("https://cdn.jsdelivr.net/"):
                return _Response(b"1.2.3.4:8080\n")
            raise OSError("blocked")

        result = download_list_with_mirrors(
            raw_url,
            timeout=1,
            attempts=1,
            opener=fake_urlopen,
            backoff=0,
        )
        self.assertEqual(result, b"1.2.3.4:8080\n")


if __name__ == "__main__":
    unittest.main()
