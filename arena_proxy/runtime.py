"""Application-owned runtime resources and their shutdown context.

A web or desktop application can have several temporary tunnels at once:
connections being tested, connections still starting, and the active connection.
Each front end owns one :class:`RuntimeRegistry`; worker threads opt into it with
:func:`use_runtime`.  Closing the registry closes every resource registered so
far and makes any late registration close the resource immediately instead of
leaving a daemon thread or tunnel behind.
"""

from __future__ import annotations

import threading
from contextlib import contextmanager
from contextvars import ContextVar
from typing import Callable, Dict, Iterator, Optional

from .net import EngineError


class RuntimeClosed(EngineError):
    """Raised when an application is already shutting down."""


def _close_resource(resource: object) -> None:
    close = getattr(resource, "close", None)
    if not callable(close):
        close = getattr(resource, "stop", None)
    if callable(close):
        close()


class RuntimeRegistry:
    """Track resources belonging to one application instance.

    Resources are keyed by identity rather than hashed because some resource
    objects (notably ``XrayProcess``) are unhashable dataclasses.  The registry
    deliberately does not own saved servers, settings, logs, or browser data.
    """

    def __init__(self, on_error: Optional[Callable[[str], None]] = None):
        self._lock = threading.RLock()
        self._resources: Dict[int, object] = {}
        self._closed = False
        self._on_error = on_error

    @property
    def closed(self) -> bool:
        with self._lock:
            return self._closed

    def _report(self, message: str) -> None:
        if self._on_error is not None:
            try:
                self._on_error(message)
            except Exception:
                pass

    def raise_if_closed(self) -> None:
        if self.closed:
            raise RuntimeClosed("The application is shutting down; no new tunnel can be started.")

    def register(self, resource: object) -> None:
        """Register a resource, or close it immediately if shutdown began."""

        with self._lock:
            if not self._closed:
                self._resources[id(resource)] = resource
                return
        try:
            _close_resource(resource)
        except Exception as exc:
            self._report("Could not close a late runtime resource: %s" % exc)
        raise RuntimeClosed("The application is shutting down; the runtime resource was closed.")

    def unregister(self, resource: object) -> None:
        with self._lock:
            key = id(resource)
            if self._resources.get(key) is resource:
                del self._resources[key]

    def close_all(self) -> None:
        """Close all registered resources and reject subsequent registrations."""

        with self._lock:
            if self._closed:
                return
            self._closed = True
            resources = list(self._resources.values())
            self._resources.clear()
        for resource in resources:
            try:
                _close_resource(resource)
            except Exception as exc:
                self._report("Could not close a runtime resource during shutdown: %s" % exc)


_current_runtime: ContextVar[Optional[RuntimeRegistry]] = ContextVar(
    "arena_proxy_runtime_registry", default=None
)


def current_runtime() -> Optional[RuntimeRegistry]:
    return _current_runtime.get()


@contextmanager
def use_runtime(runtime: Optional[RuntimeRegistry]) -> Iterator[None]:
    """Make ``runtime`` the owner of resources created in this worker thread."""

    token = _current_runtime.set(runtime)
    try:
        yield
    finally:
        _current_runtime.reset(token)
