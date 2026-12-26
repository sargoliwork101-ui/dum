"""Operating-system proxy management with restoration and a local HTTP bridge.

The active tunnel remains loopback-only.  Windows uses the per-user WinINet
settings; GNOME Linux uses gsettings.  Other platforms fail explicitly instead
of pretending that a system proxy was changed.
"""

from __future__ import annotations

import ast
import shutil
import subprocess
import sys
import threading
from typing import Any, Dict, Optional, Tuple
from urllib.parse import urlsplit

from .http_proxy import HttpProxyBridge
from .net import EngineError


class SystemProxyUnavailable(EngineError):
    """The platform has no usable system-proxy backend.

    This is deliberately distinct from a Windows registry failure: a local
    tunnel may still be useful, but callers must not silently browse directly.
    """


class SystemProxyBackend:
    """Small backend interface used by SystemProxyManager and tests."""

    def snapshot(self) -> Dict[Any, Any]:
        raise NotImplementedError

    def apply(self, proxy_url: str, socks_url: Optional[str] = None) -> None:
        raise NotImplementedError

    def restore(self, snapshot: Dict[Any, Any]) -> None:
        raise NotImplementedError


def _url_host_port(value: str, schemes: set) -> Tuple[str, int]:
    parsed = urlsplit(value)
    if parsed.scheme not in schemes or not parsed.hostname or parsed.port is None:
        raise EngineError("Invalid local proxy address")
    return parsed.hostname, int(parsed.port)


def _merge_windows_override(existing: str) -> str:
    # <-loopback> explicitly opts loopback back into the proxy.  Arena Proxy
    # needs the local interface to remain reachable, so remove that opt-out.
    parts = [
        part.strip()
        for part in existing.split(";")
        if part.strip() and part.strip().lower() != "<-loopback>"
    ]
    lowered = {part.lower() for part in parts}
    for item in ("<local>", "127.0.0.1", "localhost", "::1"):
        if item.lower() not in lowered:
            parts.append(item)
            lowered.add(item.lower())
    return ";".join(parts)


class WindowsSystemProxyBackend(SystemProxyBackend):
    """Per-user Windows Internet Settings backend (no administrator needed)."""

    _PATH = r"Software\Microsoft\Windows\CurrentVersion\Internet Settings"
    _NAMES = ("ProxyEnable", "ProxyServer", "ProxyOverride", "AutoConfigURL", "AutoDetect")

    def _winreg(self):
        if sys.platform != "win32":
            raise EngineError("Windows system proxy settings are only available on Windows")
        import winreg  # type: ignore[import-not-found]

        return winreg

    def snapshot(self) -> Dict[Any, Any]:
        reg = self._winreg()
        try:
            with reg.OpenKey(reg.HKEY_CURRENT_USER, self._PATH, 0, reg.KEY_READ) as key:
                result: Dict[Any, Any] = {}
                for name in self._NAMES:
                    try:
                        value, kind = reg.QueryValueEx(key, name)
                    except FileNotFoundError:
                        result[name] = None
                    else:
                        # Keep the registry type as well as the value so a
                        # missing value can be distinguished from an empty one.
                        result[name] = (kind, value)
                return result
        except FileNotFoundError:
            # A fresh Windows profile may not have created this key yet.
            return {name: None for name in self._NAMES}
        except OSError as exc:
            raise EngineError("Could not read Windows system proxy settings: %s" % exc) from exc

    @staticmethod
    def _notify_windows() -> None:
        # Registry changes are not enough for all applications; ask WinINet
        # to refresh its settings.  Notification is best-effort on old Windows.
        try:
            import ctypes

            wininet = ctypes.windll.wininet
            wininet.InternetSetOptionW(None, 39, None, 0)  # SETTINGS_CHANGED
            wininet.InternetSetOptionW(None, 37, None, 0)  # REFRESH
        except Exception:
            pass

    def _write(self, values: Dict[Any, Any]) -> None:
        reg = self._winreg()
        try:
            with reg.CreateKeyEx(
                reg.HKEY_CURRENT_USER, self._PATH, 0, reg.KEY_READ | reg.KEY_WRITE
            ) as key:
                for name, value in values.items():
                    if value is None:
                        try:
                            reg.DeleteValue(key, name)
                        except FileNotFoundError:
                            pass
                    else:
                        kind, data = value
                        reg.SetValueEx(key, name, 0, kind, data)
        except OSError as exc:
            raise EngineError("Could not write Windows system proxy settings: %s" % exc) from exc
        self._notify_windows()

    def apply(self, proxy_url: str, socks_url: Optional[str] = None) -> None:
        # Windows' Settings proxy is an HTTP proxy.  HttpProxyBridge provides
        # HTTP CONNECT and plain HTTP forwarding to the SOCKS5 tunnel.
        host, port = _url_host_port(proxy_url, {"http", "https"})
        if ":" in host and not host.startswith("["):
            host = "[" + host + "]"
        current = self.snapshot()
        existing = current.get("ProxyOverride")
        existing_text = existing[1] if existing and isinstance(existing[1], str) else ""
        reg = self._winreg()
        self._write({
            "ProxyEnable": (reg.REG_DWORD, 1),
            "ProxyServer": (reg.REG_SZ, "%s:%d" % (host, port)),
            "ProxyOverride": (reg.REG_SZ, _merge_windows_override(existing_text)),
            # Do not let a PAC file or WPAD override the proxy selected here.
            "AutoConfigURL": (reg.REG_SZ, ""),
            "AutoDetect": (reg.REG_DWORD, 0),
        })

    def restore(self, snapshot: Dict[Any, Any]) -> None:
        self._write(snapshot)


class GnomeSystemProxyBackend(SystemProxyBackend):
    """GNOME Linux proxy backend; other desktop environments fail clearly."""

    _ROOT = "org.gnome.system.proxy"
    _KEYS = (
        (_ROOT, "mode"),
        (_ROOT + ".http", "host"),
        (_ROOT + ".http", "port"),
        (_ROOT + ".https", "host"),
        (_ROOT + ".https", "port"),
        (_ROOT + ".ftp", "host"),
        (_ROOT + ".ftp", "port"),
        (_ROOT + ".socks", "host"),
        (_ROOT + ".socks", "port"),
        (_ROOT, "ignore-hosts"),
    )

    def _run(self, arguments: list) -> str:
        if not shutil.which("gsettings"):
            raise SystemProxyUnavailable("GNOME system proxy management requires gsettings")
        try:
            result = subprocess.run(
                ["gsettings"] + arguments,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                timeout=5,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            raise EngineError("Could not run gsettings: %s" % exc) from exc
        if result.returncode != 0:
            detail = result.stderr.strip() or result.stdout.strip() or "unknown error"
            raise EngineError("gsettings failed: %s" % detail)
        return result.stdout.strip()

    def _get(self, schema: str, key: str) -> Any:
        raw = self._run(["get", schema, key])
        for prefix in ("uint32 ", "int32 ", "uint64 ", "int64 "):
            if raw.startswith(prefix):
                raw = raw[len(prefix) :]
                break
        if raw.startswith("@as "):
            raw = raw[4:].strip()
        if raw == "true":
            return True
        if raw == "false":
            return False
        try:
            return ast.literal_eval(raw)
        except (SyntaxError, ValueError):
            return raw

    @staticmethod
    def _format(value: Any) -> str:
        if isinstance(value, bool):
            return "true" if value else "false"
        if isinstance(value, (list, tuple)):
            if not value:
                return "@as []"
            return "[" + ", ".join(repr(item) for item in value) + "]"
        if isinstance(value, str):
            return repr(value)
        return str(value)

    def _set(self, schema: str, key: str, value: Any) -> None:
        self._run(["set", schema, key, self._format(value)])

    def snapshot(self) -> Dict[Any, Any]:
        return {(schema, key): self._get(schema, key) for schema, key in self._KEYS}

    def apply(self, proxy_url: str, socks_url: Optional[str] = None) -> None:
        host, port = _url_host_port(proxy_url, {"http", "https"})
        if socks_url:
            socks_host, socks_port = _url_host_port(socks_url, {"socks5", "socks5h"})
        else:
            socks_host, socks_port = host, port
        self._set(self._ROOT, "mode", "manual")
        for protocol in ("http", "https", "ftp"):
            schema = self._ROOT + "." + protocol
            self._set(schema, "host", host)
            self._set(schema, "port", port)
        self._set(self._ROOT + ".socks", "host", socks_host)
        self._set(self._ROOT + ".socks", "port", socks_port)
        existing = self._get(self._ROOT, "ignore-hosts")
        hosts = list(existing) if isinstance(existing, (list, tuple)) else []
        for item in ("localhost", "127.0.0.1", "::1"):
            if item not in hosts:
                hosts.append(item)
        self._set(self._ROOT, "ignore-hosts", hosts)

    def restore(self, snapshot: Dict[Any, Any]) -> None:
        for (schema, key), value in snapshot.items():
            self._set(schema, key, value)


class UnsupportedSystemProxyBackend(SystemProxyBackend):
    def snapshot(self) -> Dict[Any, Any]:
        raise SystemProxyUnavailable(
            "System proxy management is not supported on this operating system; "
            "use Windows or GNOME Linux"
        )

    def apply(self, proxy_url: str, socks_url: Optional[str] = None) -> None:
        self.snapshot()

    def restore(self, snapshot: Dict[Any, Any]) -> None:
        self.snapshot()


def default_system_proxy_backend() -> SystemProxyBackend:
    if sys.platform == "win32":
        return WindowsSystemProxyBackend()
    if sys.platform.startswith("linux"):
        return GnomeSystemProxyBackend()
    return UnsupportedSystemProxyBackend()


class SystemProxyManager:
    """Coordinate system proxy changes and their exact restoration.

    A token identifies each activation.  If a new server is activated before
    the old connection is closed, restoring the old token is a no-op and cannot
    undo the new server's proxy settings.
    """

    def __init__(self, backend: Optional[SystemProxyBackend] = None):
        self._backend = backend if backend is not None else default_system_proxy_backend()
        self._lock = threading.RLock()
        self._saved: Dict[Any, Any] = {}
        self._has_saved = False
        self._bridge: Optional[HttpProxyBridge] = None
        self._bridge_url: Optional[str] = None
        self._socks_url: Optional[str] = None
        self._active_token: Optional[int] = None
        self._next_token = 0

    @property
    def active(self) -> bool:
        with self._lock:
            return self._active_token is not None

    @property
    def proxy_url(self) -> Optional[str]:
        with self._lock:
            return self._bridge_url

    def activate(self, socks_proxy_url: str) -> int:
        host, port = _url_host_port(socks_proxy_url, {"socks5", "socks5h"})
        if host not in {"127.0.0.1", "localhost", "::1"}:
            raise EngineError("System proxy tunnel must use a loopback address")
        with self._lock:
            if self._active_token is not None and self._socks_url == socks_proxy_url:
                return int(self._active_token)
            first = not self._has_saved
            try:
                if first:
                    self._saved = self._backend.snapshot()
                    self._has_saved = True
                    previous_snapshot = self._saved
                else:
                    # Roll back to the exact settings which were active before
                    # this switch, not merely to the original first snapshot.
                    previous_snapshot = self._backend.snapshot()
            except Exception as exc:
                if isinstance(exc, EngineError):
                    raise
                raise EngineError("Could not read system proxy settings: %s" % exc) from exc

            old_bridge = self._bridge
            old_url = self._bridge_url
            old_socks_url = self._socks_url
            new_bridge: Optional[HttpProxyBridge] = None
            try:
                new_bridge = HttpProxyBridge(port)
                new_bridge.__enter__()
                self._backend.apply(new_bridge.proxy_url, socks_proxy_url)
            except Exception as exc:
                if new_bridge is not None:
                    try:
                        new_bridge.close()
                    except Exception:
                        pass
                try:
                    self._backend.restore(previous_snapshot)
                except Exception:
                    # Keep the original snapshot: close()/disconnect() can
                    # retry a transient registry or gsettings failure later.
                    if not first and old_url is not None:
                        # Best-effort fallback for backends which cannot restore
                        # a snapshot but can reapply a known local proxy URL.
                        try:
                            self._backend.apply(old_url, old_socks_url)
                        except Exception:
                            pass
                else:
                    if first:
                        self._saved = {}
                        self._has_saved = False
                if isinstance(exc, EngineError):
                    raise
                raise EngineError("Could not configure system proxy: %s" % exc) from exc

            self._bridge = new_bridge
            self._bridge_url = new_bridge.proxy_url
            self._socks_url = socks_proxy_url
            if old_bridge is not None:
                try:
                    old_bridge.close()
                except Exception:
                    pass
            self._next_token += 1
            self._active_token = self._next_token
            return self._active_token

    def restore(self, token: Optional[int] = None) -> None:
        with self._lock:
            if token is not None and token != self._active_token:
                return
            if not self._has_saved:
                return
            try:
                self._backend.restore(self._saved)
            except Exception as exc:
                if isinstance(exc, EngineError):
                    raise
                raise EngineError("Could not restore system proxy settings: %s" % exc) from exc
            bridge = self._bridge
            self._bridge = None
            self._bridge_url = None
            self._socks_url = None
            self._active_token = None
            self._saved = {}
            self._has_saved = False
            if bridge is not None:
                try:
                    bridge.close()
                except Exception:
                    pass

    def close(self) -> None:
        self.restore()

    def __enter__(self) -> "SystemProxyManager":
        return self

    def __exit__(self, *_args) -> None:
        self.close()
