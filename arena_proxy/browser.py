"""Browser discovery and clean-profile launching for an active tunnel."""

from __future__ import annotations

import os
import shutil
import subprocess
import uuid
from dataclasses import dataclass
from pathlib import Path
from typing import List, Tuple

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
) -> subprocess.Popen:
    """Open a clean browser profile which follows the system proxy.

    ``proxy_url`` remains in the signature for compatibility with existing
    callers.  The caller activates SystemProxyManager before this function;
    no browser-specific proxy server or manual SOCKS preference is written.
    """
    del proxy_url
    profile_dir.mkdir(parents=True, exist_ok=True)
    # A fresh profile prevents an old manual proxy preference or a filter
    # bypass extension from overriding the operating-system setting.
    clean_profile = profile_dir / ("system-" + uuid.uuid4().hex)
    clean_profile.mkdir()
    if browser.kind == "firefox":
        (clean_profile / "user.js").write_text(
            "user_pref(\"network.proxy.type\", 5);\n"
            "user_pref(\"network.proxy.no_proxies_on\", \"localhost,127.0.0.1,::1\");\n"
            "user_pref(\"extensions.enabled\", false);\n",
            encoding="utf-8",
        )
        command = [browser.path, "-profile", str(clean_profile), "-no-remote", target_url]
    else:
        command = [
            browser.path,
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
