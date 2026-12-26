"""Privacy-conscious traffic metadata for local proxy connections.

The monitor records destinations, timestamps, connection state and byte
counters only.  It never records packet payloads, HTTP bodies, cookies or
credentials.  Classic tunnels update it directly; Xray exposes cumulative
inbound counters through its loopback-only metrics endpoint.
"""

from __future__ import annotations

import json
import threading
import time
import uuid
from collections import OrderedDict, deque
from typing import Any, Dict, Optional, Tuple
from urllib.request import ProxyHandler, Request, build_opener


class TrafficMonitor:
    """Thread-safe traffic counters and recent connection metadata.

    Each tunnel owns one monitor.  A new connection therefore gets a fresh
    history instead of mixing bytes from an earlier session.
    """

    def __init__(self, server: str = "", source: str = "classic", max_events: int = 200):
        self.server = str(server or "")
        self.source = source if source in {"classic", "xray"} else "classic"
        self.max_events = max(1, int(max_events))
        self._lock = threading.RLock()
        self._events: "OrderedDict[str, Dict[str, Any]]" = OrderedDict()
        self._totals = [0, 0]  # uplink, downlink
        self._samples: "deque[Tuple[float, int, int]]" = deque(maxlen=5)
        self._active = True
        self._external = self.source == "xray"
        self._external_seen = False
        self._last_external = (0, 0)
        if self._external:
            self._events["xray-in0"] = self._new_event("Xray inbound", "connecting", "xray-in0")

    def _new_event(self, destination: str, status: str, identifier: Optional[str] = None) -> Dict[str, Any]:
        return {
            "id": identifier or uuid.uuid4().hex,
            "server": self.server,
            "source": self.source,
            "destination": str(destination),
            "started_at": time.time(),
            "ended_at": None,
            "uplink": 0,
            "downlink": 0,
            "status": status,
        }

    def _trim_events_locked(self) -> None:
        # Never evict an active connection just to make room for an old one.
        while len(self._events) > self.max_events:
            oldest_finished = next(
                (key for key, event in self._events.items() if event["ended_at"] is not None),
                None,
            )
            if oldest_finished is None:
                return
            del self._events[oldest_finished]

    def begin(self, destination: str) -> str:
        """Start one classic connection and return its opaque event id."""
        with self._lock:
            event = self._new_event(destination, "connecting")
            self._events[event["id"]] = event
            self._trim_events_locked()
            return str(event["id"])

    def connected(self, identifier: str) -> None:
        with self._lock:
            event = self._events.get(identifier)
            if event is not None and event["ended_at"] is None:
                event["status"] = "active"

    def add_bytes(self, identifier: str, uplink: int = 0, downlink: int = 0) -> None:
        """Count bytes after a successful relay write.

        Unknown ids are deliberately ignored.  This makes late callbacks from
        a closing tunnel harmless and prevents cross-session accounting.
        """
        try:
            up = max(0, int(uplink or 0))
            down = max(0, int(downlink or 0))
        except (TypeError, ValueError):
            return
        with self._lock:
            event = self._events.get(identifier)
            if event is None or event["ended_at"] is not None:
                return
            event["uplink"] += up
            event["downlink"] += down
            self._totals[0] += up
            self._totals[1] += down

    def finish(self, identifier: str, status: str = "done") -> None:
        with self._lock:
            event = self._events.get(identifier)
            if event is not None and event["ended_at"] is None:
                event["ended_at"] = time.time()
                event["status"] = status

    def close(self) -> None:
        """Mark this session inactive without discarding its final counters."""
        with self._lock:
            self._active = False
            now = time.time()
            for event in self._events.values():
                if event["ended_at"] is None:
                    event["ended_at"] = now
                    event["status"] = "closed"

    def sample_xray(self, uplink: int, downlink: int) -> None:
        """Accept cumulative Xray inbound counters for this process.

        Xray counters are absolute values, not deltas.  Assigning them avoids
        double counting on every UI poll.  A counter reset is handled as a new
        baseline rather than producing negative traffic.
        """
        if not self._external:
            return
        try:
            up = max(0, int(uplink or 0))
            down = max(0, int(downlink or 0))
        except (TypeError, ValueError):
            return
        with self._lock:
            if up < self._last_external[0] or down < self._last_external[1]:
                self._totals = [0, 0]
                self._samples.clear()
            self._totals = [up, down]
            self._last_external = (up, down)
            self._external_seen = True
            event = self._events.get("xray-in0")
            if event is not None:
                event["uplink"] = up
                event["downlink"] = down
                if self._active:
                    event["status"] = "active"
                    event["ended_at"] = None
                else:
                    event["status"] = "closed"

    def snapshot(
        self,
        active: Optional[bool] = None,
        xray_metrics: Optional[Dict[str, int]] = None,
    ) -> Dict[str, Any]:
        with self._lock:
            if active is not None:
                self._active = bool(active)
            if xray_metrics is not None:
                self.sample_xray(xray_metrics.get("uplink", 0), xray_metrics.get("downlink", 0))

            now = time.monotonic()
            self._samples.append((now, self._totals[0], self._totals[1]))
            # Use a short rolling window for a useful live rate without
            # retaining an unbounded history.
            while len(self._samples) > 1 and now - self._samples[0][0] > 4.0:
                self._samples.popleft()
            first = self._samples[0]
            span = max(0.001, now - first[0])
            uplink_rate = max(0.0, (self._totals[0] - first[1]) / span) if span > 0 else 0.0
            downlink_rate = max(0.0, (self._totals[1] - first[2]) / span) if span > 0 else 0.0
            events = [dict(event) for event in reversed(list(self._events.values()))]
            return {
                "active": self._active,
                "source": self.source,
                "server": self.server,
                "uplink": self._totals[0],
                "downlink": self._totals[1],
                "uplink_rate": round(uplink_rate, 3),
                "downlink_rate": round(downlink_rate, 3),
                "connections": len(events),
                "active_connections": sum(1 for event in events if event["ended_at"] is None),
                "events": events,
                # For Xray this describes the current metrics request, not
                # whether a previous sample existed.  The UI can retain the
                # last known totals while showing that live metrics are absent.
                "metrics_available": not self._external or xray_metrics is not None,
                "metrics_seen": self._external_seen,
            }

    @staticmethod
    def empty_snapshot() -> Dict[str, Any]:
        return {
            "active": False,
            "source": "",
            "server": "",
            "uplink": 0,
            "downlink": 0,
            "uplink_rate": 0,
            "downlink_rate": 0,
            "connections": 0,
            "active_connections": 0,
            "events": [],
            "metrics_available": False,
            "metrics_seen": False,
        }


def read_xray_metrics(port: int, timeout: float = 0.8) -> Optional[Dict[str, int]]:
    """Read Xray's loopback ``/debug/vars`` inbound counters.

    The direct opener is intentional: environment proxy variables must never
    redirect this local monitoring request.  Any malformed or unavailable
    response simply means that live metrics are not ready yet.
    """
    if not isinstance(port, int) or isinstance(port, bool) or not 1 <= port <= 65535:
        return None
    request = Request(
        "http://127.0.0.1:%d/debug/vars" % port,
        headers={"Accept": "application/json", "Cache-Control": "no-cache"},
    )
    try:
        opener = build_opener(ProxyHandler({}))
        with opener.open(request, timeout=timeout) as response:
            raw = response.read(2 * 1024 * 1024)
        payload = json.loads(raw.decode("utf-8"))
        stats = payload.get("stats") if isinstance(payload, dict) else None
        if not isinstance(stats, dict):
            return None
        inbound = stats.get("inbound", stats)
        if not isinstance(inbound, dict):
            return None
        values = inbound.get("in0", {})
        if not isinstance(values, dict):
            values = {}
        return {
            "uplink": max(0, int(values.get("uplink", 0) or 0)),
            "downlink": max(0, int(values.get("downlink", 0) or 0)),
        }
    except Exception:
        # Metrics are observational only; a failed scrape must never interrupt
        # the proxy connection or produce a noisy error on every UI poll.
        return None
