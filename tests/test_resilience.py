import io
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from arena_proxy.engine import EngineError, test_server
from arena_proxy.http_client import download_bytes, download_to_file
from arena_proxy.models import Settings


class _Response:
    def __init__(self, body):
        self._body = io.BytesIO(body)

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return False

    def read(self, limit=-1):
        return self._body.read(limit)


class ConnectivityFallbackTests(unittest.TestCase):
    def test_blocked_primary_url_uses_fallback_without_reconnecting(self):
        connection = mock.Mock()
        connection.port = 12345
        settings = Settings(
            test_url="https://primary.invalid/",
            fallback_test_urls="https://fallback.invalid/",
            timeout=3,
        )
        stages = []
        with mock.patch("arena_proxy.engine.connect_server", return_value=connection), mock.patch(
            "arena_proxy.engine.request_through_proxy",
            side_effect=[EngineError("blocked"), (204, 23, 0)],
        ) as request:
            result = test_server(
                mock.Mock(),
                settings,
                mock.Mock(),
                stages.append,
            )

        self.assertTrue(result.ok)
        self.assertEqual(result.http_status, 204)
        self.assertEqual(result.ping_ms, 23)
        self.assertEqual(
            [call.args[1] for call in request.call_args_list],
            ["https://primary.invalid/", "https://fallback.invalid/"],
        )
        self.assertEqual(stages, ["connecting", "requesting", "retrying", "checking"])
        connection.close.assert_called_once_with()

    def test_fallback_setting_is_normalized_deduplicated_and_bounded(self):
        settings = Settings(
            fallback_test_urls=[
                "https://one.invalid/",
                "https://one.invalid/",
                "https://two.invalid/",
                "https://three.invalid/",
                "https://four.invalid/",
            ]
        ).normalized()
        candidates = settings.test_url_candidates()
        self.assertEqual(candidates[0], settings.test_url)
        self.assertEqual(len(candidates), 4)
        self.assertEqual(len(candidates), len(set(candidates)))
        self.assertIsInstance(settings.fallback_test_urls, str)


class DownloadResilienceTests(unittest.TestCase):
    def test_transient_download_failure_is_retried(self):
        opener = mock.Mock(side_effect=[OSError("offline"), _Response(b"list")])
        with mock.patch("arena_proxy.http_client.time.sleep") as sleep:
            raw = download_bytes(
                "https://example.invalid/list.txt",
                attempts=2,
                opener=opener,
                backoff=0.1,
            )
        self.assertEqual(raw, b"list")
        self.assertEqual(opener.call_count, 2)
        sleep.assert_called_once_with(0.1)

    def test_failed_file_download_removes_partial_file(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "archive.zip"
            partial = Path(directory) / "archive.part"
            with self.assertRaises(OSError):
                download_to_file(
                    "https://example.invalid/archive.zip",
                    destination,
                    attempts=1,
                    opener=mock.Mock(side_effect=OSError("offline")),
                    partial_path=partial,
                )
            self.assertFalse(destination.exists())
            self.assertFalse(partial.exists())

    def test_file_download_is_replaced_only_after_complete_response(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "archive.zip"
            partial = Path(directory) / "archive.part"
            opener = mock.Mock(side_effect=[OSError("offline"), _Response(b"archive")])
            result = download_to_file(
                "https://example.invalid/archive.zip",
                destination,
                attempts=2,
                opener=opener,
                partial_path=partial,
                backoff=0,
            )
            self.assertEqual(result, destination)
            self.assertEqual(destination.read_bytes(), b"archive")
            self.assertFalse(partial.exists())


if __name__ == "__main__":
    unittest.main()
