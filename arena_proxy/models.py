"""Small data models shared by the parser, engine and desktop UI."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any, Dict, List


DEFAULT_TEST_URL = "https://www.gstatic.com/generate_204"
DEFAULT_FALLBACK_TEST_URLS = (
    "https://www.google.com/generate_204",
    "https://cp.cloudflare.com/generate_204",
)
MAX_TEST_URLS = 4


@dataclass
class Server:
    """A saved HTTP/SOCKS server or a parsed Xray share link.

    ``outbound`` is deliberately not written to disk.  Xray links are stored
    as their original share link and are parsed again with the whitelist when
    loaded, so a saved file cannot inject arbitrary Xray configuration.
    """

    id: str
    name: str
    kind: str  # xray, http or socks5
    address: str
    port: int
    link: str = ""
    outbound: Dict[str, Any] = field(default_factory=dict, repr=False)
    ping: int = 99999
    status: str = "unchecked"
    country: str = "-"
    last_success: str = "-"
    can_fragment: bool = False
    own: bool = False
    udp: bool = False
    label: str = ""

    @property
    def url(self) -> str:
        if self.kind == "xray":
            return "xray://" + self.id
        if self.kind in {"http", "socks5"} and self.link:
            # Keep explicitly supplied classic-proxy credentials when the
            # entry is saved and loaded again.
            return self.link
        scheme = "socks5" if self.kind == "socks5" else "http"
        host = self.address
        if ":" in host and not host.startswith("["):
            host = "[" + host + "]"
        return "%s://%s:%d" % (scheme, host, self.port)

    @property
    def display_address(self) -> str:
        host = self.address
        if ":" in host and not host.startswith("["):
            host = "[" + host + "]"
        return "%s:%d" % (host, self.port)

    @property
    def protocol_label(self) -> str:
        if self.kind == "xray":
            return self.label or "Xray"
        return self.kind.upper()

    def saved_line(self) -> str:
        date = self.last_success or "-"
        if self.kind == "xray":
            return "%s|%d|%s|%s|%s" % (
                self.url,
                self.ping,
                self.country or "-",
                date,
                self.link,
            )
        return "%s|%d|%s|%s" % (self.url, self.ping, self.country or "-", date)


@dataclass
class TestResult:
    ok: bool
    ping_ms: int = 99999
    http_status: int = 0
    message: str = ""
    elapsed_ms: int = 0


@dataclass
class Settings:
    target_url: str = "https://arena.ai/"
    test_url: str = "https://www.gstatic.com/generate_204"
    timeout: int = 12
    workers: int = 3
    browser: str = "auto"
    xray_path: str = ""
    auto_connect: bool = False
    auto_discover: bool = True
    scan_v2ray: bool = True
    scan_classic: bool = True
    # The web interface has two deliberately different levels of detail.
    # Keep these at the end so positional construction of older Settings
    # objects remains compatible.
    ui_mode: str = "simple"
    # A single blocked test domain must not make a working proxy look dead.
    # The primary URL is always tried first; these are used only as fallbacks.
    fallback_test_urls: str = ",".join(DEFAULT_FALLBACK_TEST_URLS)

    def test_url_candidates(self) -> List[str]:
        """Return the primary URL and a bounded, de-duplicated fallback list.

        The setting accepts either a comma/newline-separated string (the web
        UI format) or a list when loaded from an older/hand-written JSON file.
        No network request is made while normalizing or inspecting settings.
        """

        if isinstance(self.fallback_test_urls, (list, tuple)):
            fallback_values = self.fallback_test_urls
        else:
            fallback_values = re.split(r"[\r\n,]+", str(self.fallback_test_urls or ""))
        candidates: List[str] = []
        for value in [self.test_url] + list(fallback_values):
            candidate = str(value or "").strip()
            if candidate and candidate not in candidates:
                candidates.append(candidate)
            if len(candidates) >= MAX_TEST_URLS:
                break
        return candidates

    def normalized(self) -> "Settings":
        self.target_url = str(self.target_url or "https://arena.ai/").strip() or "https://arena.ai/"
        self.test_url = str(self.test_url or DEFAULT_TEST_URL).strip() or DEFAULT_TEST_URL
        if isinstance(self.fallback_test_urls, (list, tuple)):
            self.fallback_test_urls = ",".join(
                str(value).strip() for value in self.fallback_test_urls if str(value or "").strip()
            )
        else:
            self.fallback_test_urls = str(self.fallback_test_urls or "").strip()
        self.browser = str(self.browser or "auto")
        self.xray_path = str(self.xray_path or "")
        self.ui_mode = str(self.ui_mode or "simple").strip().lower()
        if self.ui_mode not in {"simple", "advanced"}:
            self.ui_mode = "simple"
        try:
            self.timeout = max(3, min(60, int(self.timeout)))
        except (TypeError, ValueError):
            self.timeout = 12
        try:
            self.workers = max(1, min(8, int(self.workers)))
        except (TypeError, ValueError):
            self.workers = 3
        for key in ("auto_connect", "auto_discover", "scan_v2ray", "scan_classic"):
            value = getattr(self, key)
            if not isinstance(value, bool):
                setattr(self, key, value is True or str(value).lower() in {"1", "true", "yes", "on"})
        return self


def utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M")


def optional_text(value: Any) -> str:
    return "" if value is None else str(value)
