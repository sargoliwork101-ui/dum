"""Bounded, retrying HTTP downloads shared by list and engine installers.

The helpers deliberately accept an ``opener`` argument.  Front ends can keep
their existing dependency-injection/test patch points while all callers get
the same timeout, size-limit and partial-file behavior.
"""

from __future__ import annotations

import re
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Callable, Dict, Optional, Tuple
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


DEFAULT_BACKOFF = 0.25


def _retryable(error: BaseException) -> bool:
    """Retry transient transport failures, not ordinary HTTP 4xx responses."""

    if isinstance(error, HTTPError):
        return error.code in {408, 425, 429} or error.code >= 500
    return isinstance(error, (URLError, TimeoutError, OSError))


def _request(url: str, headers: Optional[Dict[str, str]]) -> Request:
    request_headers = headers if headers is not None else {"User-Agent": "Arena-Proxy-Python/9.0"}
    return Request(url, headers=request_headers)


def _sleep_before_retry(attempt: int, backoff: float) -> None:
    if backoff > 0:
        time.sleep(backoff * (2**attempt))


def download_bytes(
    url: str,
    *,
    timeout: float = 15,
    max_bytes: int = 5 * 1024 * 1024,
    attempts: int = 2,
    opener: Optional[Callable] = None,
    headers: Optional[Dict[str, str]] = None,
    backoff: float = DEFAULT_BACKOFF,
) -> bytes:
    """Download at most ``max_bytes`` and retry transient failures.

    ``opener`` has the same call signature as :func:`urllib.request.urlopen`.
    The final transport exception is allowed to propagate so callers can add
    their own context without losing the original error.
    """

    if max_bytes < 1:
        raise ValueError("max_bytes must be positive")
    attempts = max(1, int(attempts))
    open_url = opener if opener is not None else urlopen
    last_error: Optional[BaseException] = None
    for attempt in range(attempts):
        try:
            with open_url(_request(url, headers), timeout=timeout) as response:
                raw = response.read(max_bytes + 1)
            if len(raw) > max_bytes:
                raise ValueError("The downloaded file is too large")
            return raw
        except Exception as exc:  # preserve the caller's original exception
            last_error = exc
            if not _retryable(exc) or attempt + 1 >= attempts:
                raise
            _sleep_before_retry(attempt, backoff)
    if last_error is not None:  # pragma: no cover - defensive for custom openers
        raise last_error
    raise OSError("The download did not run")


def mirror_urls(url: str) -> Tuple[str, ...]:
    """Return jsDelivr mirrors for a raw GitHub file URL.

    This is the same fallback strategy used by the legacy BAT: raw GitHub is
    tried first, then independent jsDelivr hosts when it is slow or blocked.
    """

    match = re.match(
        r"^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/"
        r"(?:refs/heads/)?([^/]+)/(.+)$",
        url,
    )
    if not match:
        return ()
    owner, repository, branch, path = match.groups()
    return tuple(
        "https://%s.jsdelivr.net/gh/%s/%s@%s/%s"
        % (host, owner, repository, branch, path)
        for host in ("cdn", "fastly", "gcore")
    )


def download_list_with_mirrors(
    url: str,
    *,
    timeout: float = 15,
    max_bytes: int = 5 * 1024 * 1024,
    attempts: int = 2,
    opener: Optional[Callable] = None,
    headers: Optional[Dict[str, str]] = None,
    backoff: float = DEFAULT_BACKOFF,
) -> bytes:
    """Download a non-empty list, falling back to parallel CDN mirrors.

    A raw GitHub URL gets one direct attempt because its mirrors provide the
    resilience.  Other URLs retain the normal bounded retry behavior.  All
    mirror requests have independent sockets and a finite timeout.
    """

    mirrors = mirror_urls(url)

    def fetch(target: str, attempt_count: int) -> bytes:
        raw = download_bytes(
            target,
            timeout=timeout,
            max_bytes=max_bytes,
            attempts=attempt_count,
            opener=opener,
            headers=headers,
            backoff=backoff,
        )
        if not raw.strip():
            raise ValueError("The downloaded list is empty")
        return raw

    try:
        return fetch(url, 1 if mirrors else attempts)
    except Exception as direct_error:
        if not mirrors:
            raise
        # Exception target variables are cleared after the except block.
        last_error: Exception = direct_error

    with ThreadPoolExecutor(max_workers=len(mirrors)) as pool:
        futures = [pool.submit(fetch, mirror, 1) for mirror in mirrors]
        for future in as_completed(futures):
            try:
                return future.result()
            except Exception as exc:
                last_error = exc
    raise last_error


def download_to_file(
    url: str,
    destination: Path,
    *,
    timeout: float = 45,
    max_bytes: int = 100 * 1024 * 1024,
    attempts: int = 2,
    opener: Optional[Callable] = None,
    headers: Optional[Dict[str, str]] = None,
    backoff: float = DEFAULT_BACKOFF,
    partial_path: Optional[Path] = None,
) -> Path:
    """Download to a partial file and atomically replace ``destination``.

    A failed or interrupted download never leaves an apparently valid archive
    behind.  The destination is replaced only after the complete response has
    been written; callers still need to verify its cryptographic hash.
    """

    if max_bytes < 1:
        raise ValueError("max_bytes must be positive")
    destination = Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    partial = Path(partial_path) if partial_path is not None else destination.with_name(destination.name + ".part")
    partial.parent.mkdir(parents=True, exist_ok=True)
    open_url = opener if opener is not None else urlopen
    attempts = max(1, int(attempts))

    for attempt in range(attempts):
        try:
            written = 0
            with open_url(_request(url, headers), timeout=timeout) as response, partial.open("wb") as output:
                while True:
                    chunk = response.read(256 * 1024)
                    if not chunk:
                        break
                    written += len(chunk)
                    if written > max_bytes:
                        raise ValueError("The downloaded file is too large")
                    output.write(chunk)
            partial.replace(destination)
            return destination
        except Exception as exc:
            try:
                partial.unlink()
            except OSError:
                pass
            if not _retryable(exc) or attempt + 1 >= attempts:
                raise
            _sleep_before_retry(attempt, backoff)
    raise OSError("The download did not run")  # pragma: no cover
