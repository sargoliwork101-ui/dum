"""Browser discovery and clean-profile launching for an active tunnel."""

from __future__ import annotations

import os
import shutil
import subprocess
import uuid
from dataclasses import dataclass
from pathlib import Path
from typing import List, Tuple
from urllib.parse import urlsplit

from .net import EngineError


@dataclass(frozen=True)
class Browser:
    name: str
    path: str
    kind: str


def find_browsers() -> List[Browser]:
    candidates: List[Tuple[str, str, str]] = []
    if os.name == "nt":
        local = os.environ.get("LOCALAPPDATA", "")
        program = os.environ.get("ProgramFiles", "")
        program_x86 = os.environ.get("ProgramFiles(x86)", "")
        candidates.extend(
            [
                ("Google Chrome", str(Path(program) / "Google/Chrome/Application/chrome.exe"), "chromium"),
                ("Google Chrome", str(Path(local) / "Google/Chrome/Application/chrome.exe"), "chromium"),
                ("Microsoft Edge", str(Path(program_x86) / "Microsoft/Edge/Application/msedge.exe"), "chromium"),
                ("Microsoft Edge", str(Path(program) / "Microsoft/Edge/Application/msedge.exe"), "chromium"),
                ("Brave", str(Path(program_x86) / "BraveSoftware/Brave-Browser/Application/brave.exe"), "chromium"),
                ("Brave", str(Path(local) / "BraveSoftware/Brave-Browser/Application/brave.exe"), "chromium"),
                ("Firefox", str(Path(program) / "Mozilla Firefox/firefox.exe"), "firefox"),
                ("Opera", str(Path(local) / "Programs/Opera/opera.exe"), "chromium"),
                ("Vivaldi", str(Path(local) / "Vivaldi/Application/vivaldi.exe"), "chromium"),
            ]
        )
    else:
        for name, executable, kind in (
            ("Google Chrome", "google-chrome", "chromium"),
            ("Chromium", "chromium", "chromium"),
            ("Firefox", "firefox", "firefox"),
        ):
            path = shutil.which(executable)
            if path:
                candidates.append((name, path, kind))
    result: List[Browser] = []
    seen = set()
    for name, path, kind in candidates:
        if path and Path(path).is_file() and path not in seen:
            seen.add(path)
            result.append(Browser(name, path, kind))
    return result


def launch_browser(
    browser: Browser,
    proxy_url: str,
    target_url: str,
    profile_dir: Path,
    browser_proxy: bool = False,
) -> subprocess.Popen:
    """Open a clean browser profile using system or explicit proxy settings.

    The default remains system-proxy based for compatibility with existing
    callers.  ``browser_proxy=True`` is used for browser-only connections and
    expects an HTTP CONNECT bridge URL, so no Windows/GNOME settings are
    changed and HTTPS as well as HTTP traffic uses the selected tunnel.
    """
    firefox_proxy = ""
    chromium_proxy: List[str] = []
    if browser_proxy:
        try:
            parsed = urlsplit(proxy_url)
            port = parsed.port
        except ValueError as exc:
            raise EngineError("Invalid browser proxy address") from exc
        if parsed.scheme not in {"http", "https"} or not parsed.hostname or port is None:
            raise EngineError("Browser-only mode needs a local HTTP proxy bridge")
        host = parsed.hostname
        firefox_proxy = (
            "user_pref(\"network.proxy.http\", \"%s\");\n" % host
            + "user_pref(\"network.proxy.http_port\", %d);\n" % port
            + "user_pref(\"network.proxy.ssl\", \"%s\");\n" % host
            + "user_pref(\"network.proxy.ssl_port\", %d);\n" % port
            + "user_pref(\"network.proxy.share_proxy_settings\", true);\n"
        )
        chromium_proxy = ["--proxy-server=%s" % proxy_url]

    profile_dir.mkdir(parents=True, exist_ok=True)
    # A fresh profile prevents an old manual proxy preference or a filter
    # bypass extension from overriding the selected proxy mode.
    clean_profile = profile_dir / ("system-" + uuid.uuid4().hex)
    clean_profile.mkdir()
    if browser.kind == "firefox":
        preferences = "user_pref(\"network.proxy.type\", %d);\n" % (1 if browser_proxy else 5)
        preferences += firefox_proxy
        preferences += (
            "user_pref(\"network.proxy.no_proxies_on\", \"localhost,127.0.0.1,::1\");\n"
            "user_pref(\"extensions.enabled\", false);\n"
        )
        (clean_profile / "user.js").write_text(preferences, encoding="utf-8")
        command = [browser.path, "-profile", str(clean_profile), "-no-remote", target_url]
    else:
        command = [
            browser.path,
            *chromium_proxy,
            "--disable-extensions",
            "--user-data-dir=%s" % clean_profile,
            "--no-first-run",
            "--no-default-browser-check",
            target_url,
        ]
    try:
        return subprocess.Popen(command)
    except OSError as exc:
        raise EngineError("Could not open %s: %s" % (browser.name, exc)) from exc
