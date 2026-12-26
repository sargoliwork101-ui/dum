"""Background discovery of public proxy lists.

The source URLs are the fresh list sources already shipped in the legacy BAT.
Nothing from a downloaded list is copied into an Xray configuration: every
share link goes through the same whitelist parser as manually pasted links.
Classic lists may contain bare ``host:port`` rows; those rows are given the
source's HTTP or SOCKS5 scheme and then validated as public proxies only.
"""

from __future__ import annotations

import re
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from typing import Callable, Dict, List, Optional, Sequence, Tuple
from urllib.request import Request, urlopen

from .models import Server
from .share_links import ShareLinkError, extract_links, parse_classic, parse_share_link


MAX_LIST_BYTES = 5 * 1024 * 1024
MAX_CANDIDATES_PER_SOURCE = 1000
MAX_TOTAL_SERVERS = 2000
DOWNLOAD_TIMEOUT = 15
DOWNLOAD_WORKERS = 6


@dataclass(frozen=True)
class DiscoverySource:
    url: str
    kind: str  # xray, http or socks5; kind is the default for bare classic rows
    share: bool = False


# V2Ray/Xray lists from the legacy BAT.  These are inputs to the whitelist,
# not a claim that every entry in a list is reachable or safe to use.
XRAY_LIST_URLS: Tuple[str, ...] = (
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_1.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_1.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_2.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_2.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_3.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_3.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_4.txt",
    "https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_4.txt",
    "https://raw.githubusercontent.com/liketolivefree/kobabi/main/sub.txt",
    "https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/verified/configs.txt",
    "https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/iran.txt",
)

# A compact set of the freshest classic sources from the BAT.  Redundant
# mirrors are intentionally omitted so a startup scan does not download the
# same proxies dozens of times.
CLASSIC_LIST_SOURCES: Tuple[DiscoverySource, ...] = (
    DiscoverySource("https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/socks5/data.txt", "socks5"),
    DiscoverySource("https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/http/data.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/https/data.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/socks5_all.txt", "socks5"),
    DiscoverySource("https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/http_ssl.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/http_elite.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/socks5/data.txt", "socks5"),
    DiscoverySource("https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/http/data.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/https/data.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/socks5.txt", "socks5"),
    DiscoverySource("https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/http.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/https.txt", "http"),
    DiscoverySource("https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/socks5.txt", "socks5"),
    DiscoverySource("https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/http.txt", "http"),
)

DISCOVERY_SOURCES: Tuple[DiscoverySource, ...] = tuple(
    DiscoverySource(url, "xray", share=True) for url in XRAY_LIST_URLS
) + CLASSIC_LIST_SOURCES


@dataclass
class DiscoveryResult:
    servers: List[Server]
    errors: List[str]
    skipped: int
    downloaded: int
    truncated: bool = False


def _download(source: DiscoverySource, timeout: int) -> str:
    request = Request(source.url, headers={"User-Agent": "Arena-Proxy-Python/9.0"})
    with urlopen(request, timeout=timeout) as response:
        raw = response.read(MAX_LIST_BYTES + 1)
    if len(raw) > MAX_LIST_BYTES:
        raise ValueError("The downloaded list is too large")
    return raw.decode("utf-8", "replace")


def _parse_share_text(text: str) -> Tuple[List[Server], int]:
    links = extract_links(text)
    servers: List[Server] = []
    skipped = 0
    if not links and text.strip():
        skipped += 1
    for link in links[:MAX_CANDIDATES_PER_SOURCE]:
        try:
            server = parse_share_link(link)
        except (ShareLinkError, ValueError, TypeError):
            skipped += 1
            continue
        if server.kind == "xray":
            servers.append(server)
        else:
            skipped += 1
    skipped += max(0, len(links) - MAX_CANDIDATES_PER_SOURCE)
    return servers, skipped


_CLASSIC_ROW_RE = re.compile(
    r"(?<![A-Za-z0-9@.])(?P<host>\[[0-9A-Fa-f:]+\]|[A-Za-z0-9_][A-Za-z0-9._-]*):(?P<port>\d{2,5})(?!\d)"
)


def _parse_classic_text(text: str, default_kind: str) -> Tuple[List[Server], int]:
    servers: List[Server] = []
    skipped = 0
    rows = 0

    def parse(link: str) -> Optional[Server]:
        try:
            return parse_classic(link, allow_private=False)
        except (ShareLinkError, ValueError, TypeError):
            return None

    for raw_line in re.split(r"[\r\n]+", text.replace("&amp;", "&").replace("\\u0026", "&")):
        candidate = raw_line.strip().strip("\"'")
        if not candidate or candidate.startswith("#"):
            continue
        rows += 1
        if rows > MAX_CANDIDATES_PER_SOURCE:
            skipped += 1
            continue
        if "://" in candidate:
            scheme = candidate.split("://", 1)[0].lower()
            # HTTPS proxy URLs and unsupported schemes are not silently
            # converted into a different protocol.
            if scheme not in {"http", "socks5", "socks5h"}:
                skipped += 1
                continue
            server = parse(candidate)
            if server is None:
                skipped += 1
            else:
                servers.append(server)
            continue

        # Most lists contain one bare host:port per line.  If a list has
        # labels/CSV around the address, extract only host:port-shaped values;
        # lines containing another scheme are never reinterpreted as classic
        # proxies.
        server = parse("%s://%s" % (default_kind, candidate))
        if server is not None:
            servers.append(server)
            continue
        matches = list(_CLASSIC_ROW_RE.finditer(candidate))
        if not matches:
            skipped += 1
            continue
        if len(matches) == 1 and matches[0].group(0) == candidate:
            # The complete row was already rejected (for example a private
            # address); do not count the same row twice during fallback.
            skipped += 1
            continue
        for match in matches:
            rows += 1
            if rows > MAX_CANDIDATES_PER_SOURCE:
                skipped += 1
                continue
            host = match.group("host")
            server = parse("%s://%s:%s" % (default_kind, host, match.group("port")))
            if server is None:
                skipped += 1
            else:
                servers.append(server)
    return servers, skipped


def discover_servers(
    sources: Sequence[DiscoverySource] = DISCOVERY_SOURCES,
    timeout: int = DOWNLOAD_TIMEOUT,
    max_workers: int = DOWNLOAD_WORKERS,
    progress: Optional[Callable[[int, int], None]] = None,
) -> DiscoveryResult:
    """Download and validate lists in parallel without changing the store."""
    source_list = list(sources)
    found: List[Server] = []
    errors: List[str] = []
    skipped = 0
    downloaded = 0
    if progress is not None:
        try:
            progress(0, len(source_list))
        except Exception:
            pass
    with ThreadPoolExecutor(max_workers=max(1, min(12, max_workers))) as pool:
        futures = {pool.submit(_download, source, timeout): source for source in source_list}
        for completed, future in enumerate(as_completed(futures), 1):
            source = futures[future]
            try:
                text = future.result()
                downloaded += 1
                if source.share:
                    servers, source_skipped = _parse_share_text(text)
                else:
                    servers, source_skipped = _parse_classic_text(text, source.kind)
                found.extend(servers)
                skipped += source_skipped
            except Exception as exc:  # one unavailable list must not erase others
                errors.append("%s: %s" % (source.url, exc))
            if progress is not None:
                try:
                    progress(completed, len(source_list))
                except Exception:
                    pass

    # A proxy can occur in several sources.  Keep one checked Server object,
    # rather than allowing duplicate rows or repeated writes to the store.
    unique: Dict[str, Server] = {}
    for server in found:
        unique.setdefault(server.url, server)
    servers = list(unique.values())
    truncated = len(servers) > MAX_TOTAL_SERVERS
    if truncated:
        servers = servers[:MAX_TOTAL_SERVERS]
    return DiscoveryResult(servers, errors, skipped, downloaded, truncated)
