"""Persistent server list and settings, compatible with the legacy files."""

from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from .models import Server, Settings, utc_now
from .share_links import ShareLinkError, extract_links, parse_classic, parse_share_link


SAVE_HEADER = (
    "# Arena proxy list - saved by My-Proxy.py, best ping first\n"
    "# proxy | ping in ms (99999 = failed last check) | country | last success | Xray link\n"
)


def app_data_dir() -> Path:
    if os.name == "nt" and os.environ.get("LOCALAPPDATA"):
        return Path(os.environ["LOCALAPPDATA"]) / "ArenaProxyPython"
    return Path.home() / ".arena_proxy"


class ServerStore:
    """Load, add, remove and atomically save servers.

    The legacy ``Arena-Saved-Proxies.txt`` and ``Arena-My-Configs.txt`` formats
    are retained.  Unknown lines are kept verbatim when saving so an unsupported
    future link is not silently destroyed.
    """

    def __init__(self, base_dir: Path, settings_path: Optional[Path] = None):
        self.base_dir = Path(base_dir)
        self.base_dir.mkdir(parents=True, exist_ok=True)
        self.saved_path = self.base_dir / "Arena-Saved-Proxies.txt"
        self.own_path = self.base_dir / "Arena-My-Configs.txt"
        self.settings_path = settings_path or (app_data_dir() / "settings.json")
        self.servers: Dict[str, Server] = {}
        self._unparsed: List[str] = []
        self.settings = Settings()
        self.load_settings()
        self.load()

    @staticmethod
    def _sort_key(item: Server) -> Tuple[int, int, str]:
        # A successful test always has a real ping below the failure sentinel.
        # Keep unsuccessful/untested rows after all working rows, then order
        # working rows from lowest to highest latency.
        working = item.ping < 99999
        return (0 if working else 1, item.ping if working else 99999, item.url)

    def all(self) -> List[Server]:
        return sorted(self.servers.values(), key=self._sort_key)

    @staticmethod
    def _saved_status(server: Server) -> str:
        if server.ping < 99999:
            return "working"
        return "failed" if server.last_success not in {"", "-"} else "unchecked"

    def get(self, url: str) -> Optional[Server]:
        return self.servers.get(url)

    def working(self) -> List[Server]:
        return [item for item in self.all() if item.ping < 99999]

    def _read_text(self, path: Path) -> str:
        try:
            return path.read_text(encoding="utf-8-sig", errors="replace")
        except FileNotFoundError:
            return ""
        except OSError:
            return ""

    def _add_parsed(self, server: Server, own: bool = False) -> None:
        server.own = own or server.own
        # A user's own config takes precedence over a public list entry with
        # the same identity, while retaining one row in the UI.
        old = self.servers.get(server.url)
        if old is not None and old.own and not server.own:
            return
        self.servers[server.url] = server

    def _load_saved_line(self, line: str) -> None:
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            return
        try:
            if stripped.lower().startswith("xray://"):
                # The link itself may contain '|'; it is the fifth field.
                fields = stripped.split("|", 4)
                if len(fields) < 5 or not fields[4].strip():
                    self._unparsed.append(stripped)
                    return
                url = fields[0].strip()
                identifier = url[7:]
                server = parse_share_link(fields[4].strip(), identifier.endswith("-f"))
                server.id = identifier
                server.ping = int(fields[1]) if fields[1].strip().isdigit() else 99999
                server.country = (fields[2].strip() or "-") if len(fields) > 2 else "-"
                server.last_success = (fields[3].strip() or "-") if len(fields) > 3 else "-"
                server.status = self._saved_status(server)
                self._add_parsed(server)
                return
            if stripped.lower().startswith(("http://", "socks5://", "socks5h://")):
                fields = stripped.split("|", 3)
                server = parse_classic(fields[0].strip(), allow_private=True)
                server.ping = int(fields[1]) if len(fields) > 1 and fields[1].strip().isdigit() else 99999
                server.country = (fields[2].strip() or "-") if len(fields) > 2 else "-"
                server.last_success = (fields[3].strip() or "-") if len(fields) > 3 else "-"
                server.status = self._saved_status(server)
                self._add_parsed(server)
                return
            links = extract_links(stripped)
            if not links:
                self._unparsed.append(stripped)
                return
            for link in links:
                self._add_parsed(self._parse_link(link))
        except (ShareLinkError, ValueError, TypeError):
            self._unparsed.append(stripped)

    @staticmethod
    def _parse_link(link: str, allow_private_classic: bool = False) -> Server:
        if link.lower().startswith(("http://", "socks5://", "socks5h://")):
            return parse_classic(link, allow_private=allow_private_classic)
        return parse_share_link(link)

    def load(self) -> None:
        self.servers.clear()
        self._unparsed.clear()
        for line in self._read_text(self.saved_path).splitlines():
            self._load_saved_line(line)
        # My configs are plain one-link-per-line files in the legacy version.
        for line in self._read_text(self.own_path).splitlines():
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue
            for link in extract_links(stripped):
                try:
                    self._add_parsed(self._parse_link(link, allow_private_classic=True), own=True)
                except ShareLinkError:
                    # Do not reject the whole file because of one bad link.
                    continue

    def add_text(self, text: str, own: bool = False) -> Tuple[List[Server], List[str]]:
        added: List[Server] = []
        errors: List[str] = []
        raw_text = text or ""
        links = extract_links(raw_text)
        if not links and raw_text.strip() and not raw_text.lstrip().startswith("#"):
            errors.append("No supported link was found; check the link or use a base64-encoded list.")
        elif links and re.search(r"(?:vless|vmess|trojan|ss|hysteria2|hy2|http|socks5h?)://", raw_text, re.IGNORECASE):
            # Do not silently discard a bad line when at least one other line
            # is valid.  Base64-only input is handled by extract_links above.
            supported = re.compile(r"^(?:vless|vmess|trojan|ss|hysteria2|hy2|http|socks5h?)://", re.IGNORECASE)
            for line in re.split(r"[\r\n]+", raw_text):
                candidate = line.strip().strip("\"'")
                if not candidate or candidate.startswith("#") or supported.match(candidate):
                    continue
                errors.append("Unsupported or invalid line: %s" % candidate[:240])
        for link in links:
            try:
                if own and link.lower().startswith(("http://", "socks5://", "socks5h://")):
                    server = parse_classic(link, allow_private=True)
                else:
                    server = self._parse_link(link)
                self._add_parsed(server, own=own)
                added.append(server)
            except ShareLinkError as exc:
                errors.append("%s: %s" % (link, exc))
        if added:
            self.save()
        return added, errors

    def add_server(self, server: Server, save: bool = True) -> None:
        self._add_parsed(server)
        if save:
            self.save()

    def remove(self, url: str) -> bool:
        if url not in self.servers:
            return False
        del self.servers[url]
        self.save()
        return True

    def mark_result(self, server: Server, ping: int, ok: bool, message: str = "") -> None:
        server.ping = max(1, int(ping)) if ok else 99999
        server.status = "working" if ok else "failed"
        if ok:
            server.last_success = utc_now()
        self.save()

    def save(self) -> None:
        lines = [SAVE_HEADER.rstrip("\n")]
        for server in self.all():
            lines.append(server.saved_line())
        # Preserve unknown/future entries, but not lines belonging to servers
        # which are still represented in the parsed map.
        known_prefixes = {server.url for server in self.servers.values()}
        for line in self._unparsed:
            if line.split("|", 1)[0].strip() not in known_prefixes:
                lines.append(line)
        self.saved_path.parent.mkdir(parents=True, exist_ok=True)
        temporary = self.saved_path.with_suffix(self.saved_path.suffix + ".tmp")
        temporary.write_text("\n".join(lines) + "\n", encoding="utf-8")
        temporary.replace(self.saved_path)

    def load_settings(self) -> None:
        # A refresh must not retain values from a previous file when a key was
        # removed or the settings file was deleted.
        self.settings = Settings()
        try:
            data = json.loads(self.settings_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                for key in Settings().__dataclass_fields__:
                    if key in data and hasattr(self.settings, key):
                        setattr(self.settings, key, data[key])
        except (FileNotFoundError, OSError, ValueError, TypeError):
            pass
        self.settings.normalized()

    def save_settings(self) -> None:
        self.settings.normalized()
        self.settings_path.parent.mkdir(parents=True, exist_ok=True)
        temporary = self.settings_path.with_suffix(self.settings_path.suffix + ".tmp")
        temporary.write_text(
            json.dumps(self.settings.__dict__, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )
        temporary.replace(self.settings_path)
