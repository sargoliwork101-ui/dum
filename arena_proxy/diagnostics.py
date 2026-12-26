"""Sanitized diagnostic events shared by the proxy engine and front ends.

The web and desktop applications each own a log sink.  A context variable
keeps that sink local to the worker which started an operation, so parallel
server tests do not accidentally write into another application's log.
Only callers should put already-sanitized metadata in these messages; proxy
links, passwords and packet contents are never needed for diagnostics.
"""

from __future__ import annotations

from contextlib import contextmanager
from contextvars import ContextVar
from typing import Callable, Iterator, Optional


LogCallback = Callable[[str], None]
_current_log: ContextVar[Optional[LogCallback]] = ContextVar(
    "arena_proxy_diagnostic_log", default=None
)


def current_log() -> Optional[LogCallback]:
    """Return the log sink for the current worker, if one was captured."""

    return _current_log.get()


@contextmanager
def capture(callback: LogCallback) -> Iterator[None]:
    """Route diagnostic events emitted in this worker to ``callback``."""

    token = _current_log.set(callback)
    try:
        yield
    finally:
        _current_log.reset(token)


def write(callback: Optional[LogCallback], message: str) -> None:
    """Write without allowing an observability callback to break a tunnel."""

    if callback is None:
        return
    try:
        callback(message)
    except Exception:
        pass


def emit(message: str) -> None:
    """Emit to the current worker's sink, if logging was enabled."""

    write(current_log(), message)
