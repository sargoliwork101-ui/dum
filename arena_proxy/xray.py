"""Xray executable discovery, verified installation and process lifecycle."""

from __future__ import annotations

import hashlib
import os
import platform
import shutil
import socket
import subprocess
import threading
import time
import uuid
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Dict, Optional
from urllib.request import urlopen

from .diagnostics import write
from .http_client import download_to_file
from .models import Server, Settings
from .net import EngineError, free_port
from .runtime import RuntimeClosed, current_runtime


XRAY_VERSION = "26.12.22"
XRAY_ASSETS: Dict[str, str] = {
    "windows-64": "911102b2e68f91e38c44a54081657c25c586a1f4119a809b68e24c2e382a369d",
    "windows-32": "032816b84bd5405bbab7035c40ad21f2e8668b83faf0d1a7adc35e5482c22adc",
    "windows-arm64-v8a": "7617ed02a0cbe8c1257d042b3adc0ce480df148fbd60dce72259341e606811db",
    "win7-64": "9a27beb0bed3513a8384b2cf9377a9260d957a64e4c9ea2212bef07839db2cc8",
    "win7-32": "5c17b33cebec665acf2615c3a4084b2899a67b2e0aa25156ab746c5f709f47f7",
}


@dataclass
class XrayProcess:
    process: subprocess.Popen
    port: int
    config_path: Path
    log_path: Path
    _log_handle: object
    metrics_port: Optional[int] = None

    def stop(self) -> None:
        try:
            if self.process.poll() is None:
                self.process.terminate()
                try:
                    self.process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    self.process.kill()
                    self.process.wait(timeout=2)
        except OSError:
            pass
        try:
            self._log_handle.close()  # type: ignore[attr-defined]
        except Exception:
            pass


class XrayManager:
    """Find, verify and run the official Xray executable."""

    def __init__(self, work_dir: Path, settings: Settings, log: Optional[Callable[[str], None]] = None):
        self.work_dir = Path(work_dir)
        self.work_dir.mkdir(parents=True, exist_ok=True)
        self.settings = settings
        self.log = log or (lambda _message: None)
        self._exe: Optional[Path] = None
        self._ensure_lock = threading.RLock()

    @staticmethod
    def _version_ok(exe: Path) -> bool:
        try:
            result = subprocess.run(
                [str(exe), "version"],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=10,
                check=False,
            )
            return result.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            return False

    def _candidate(self) -> Optional[Path]:
        if self.settings.xray_path.strip():
            candidate = Path(self.settings.xray_path.strip()).expanduser()
            return candidate if candidate.is_file() else None
        candidates = [self.work_dir / "xray.exe", self.work_dir / "xray" / "xray.exe"]
        candidates.extend(
            Path(location)
            for location in (shutil.which("xray"), shutil.which("xray.exe"))
            if location
        )
        for candidate in candidates:
            if candidate.is_file() and self._version_ok(candidate):
                return candidate
        return None

    def ensure(self) -> Path:
        # Parallel tests may request Xray at the same time; only one download
        # and executable probe should run.
        with self._ensure_lock:
            write(self.log, "Xray executable check started")
            if self._exe and self._exe.is_file():
                write(self.log, "Xray executable ready: %s" % self._exe)
                return self._exe
            candidate = self._candidate()
            if candidate is not None and self._version_ok(candidate):
                self._exe = candidate
                write(self.log, "Xray executable ready: %s" % candidate)
                return candidate
            if self.settings.xray_path.strip():
                raise EngineError("The configured Xray executable cannot be run: " + self.settings.xray_path)
            if os.name != "nt":
                raise EngineError(
                    "Xray was not found. Install xray or set its path in Settings; "
                    "the automatic downloader currently targets Windows."
                )
            self._exe = self._download()
            return self._exe

    @staticmethod
    def _asset_name() -> str:
        machine = platform.machine().lower()
        if machine in {"arm64", "aarch64"}:
            return "windows-arm64-v8a"
        if machine in {"x86", "i386", "i686"}:
            return "windows-32"
        return "windows-64"

    def _download(self) -> Path:
        asset = self._asset_name()
        expected = XRAY_ASSETS[asset]
        filename = "Xray-%s.zip" % asset
        url = "https://github.com/XTLS/Xray-core/releases/download/v%s/%s" % (XRAY_VERSION, filename)
        directory = self.work_dir / "xray"
        directory.mkdir(parents=True, exist_ok=True)
        archive = directory / filename
        if not archive.is_file() or self._sha256(archive) != expected:
            self.log("Downloading Xray %s (one time, SHA-256 verified)..." % XRAY_VERSION)
            partial = archive.with_suffix(".part")
            try:
                download_to_file(
                    url,
                    archive,
                    timeout=45,
                    max_bytes=100 * 1024 * 1024,
                    attempts=2,
                    opener=urlopen,
                    headers={"User-Agent": "Arena-Proxy-Python"},
                    partial_path=partial,
                )
                if self._sha256(archive) != expected:
                    try:
                        archive.unlink()
                    except OSError:
                        pass
                    raise EngineError("Xray download hash mismatch")
            except Exception as exc:
                try:
                    partial.unlink()
                except OSError:
                    pass
                if isinstance(exc, EngineError):
                    raise
                raise EngineError("Could not download Xray: %s" % exc) from exc
        exe = directory / "xray.exe"
        try:
            with zipfile.ZipFile(archive) as zipped:
                names = [name for name in zipped.namelist() if name.replace("\\", "/") == "xray.exe"]
                if len(names) != 1:
                    raise EngineError("The Xray archive does not contain xray.exe")
                with zipped.open(names[0]) as source, exe.open("wb") as output:
                    shutil.copyfileobj(source, output)
        except (zipfile.BadZipFile, OSError) as exc:
            raise EngineError("Could not extract Xray: %s" % exc) from exc
        if not self._version_ok(exe):
            raise EngineError("Downloaded xray.exe did not start; check antivirus or permissions")
        try:
            archive.unlink()
        except OSError:
            pass
        self.log("Xray is ready.")
        return exe

    @staticmethod
    def _sha256(path: Path) -> str:
        digest = hashlib.sha256()
        try:
            with path.open("rb") as handle:
                for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                    digest.update(chunk)
        except OSError:
            return ""
        return digest.hexdigest()

    @staticmethod
    def config_for(
        server: Server,
        port: int,
        metrics_port: Optional[int] = None,
    ) -> Dict[str, object]:
        if not server.outbound:
            raise EngineError("This server has no Xray outbound")
        outbound = dict(server.outbound)
        outbound["tag"] = "out0"
        config: Dict[str, object] = {
            "log": {"loglevel": "warning", "access": "none"},
            "inbounds": [
                {
                    "tag": "in0",
                    "listen": "127.0.0.1",
                    "port": int(port),
                    "protocol": "socks",
                    "settings": {"auth": "noauth", "udp": False},
                }
            ],
            "outbounds": [outbound],
            "routing": {
                "domainStrategy": "AsIs",
                "rules": [{"type": "field", "inboundTag": ["in0"], "outboundTag": "out0"}],
            },
        }
        if metrics_port is not None:
            # Xray's metrics listener is loopback-only.  Inbound counters
            # describe what the local client sent and received, without
            # changing the outbound path used by the proxy.
            config["stats"] = {}
            config["policy"] = {
                "system": {
                    "statsInboundUplink": True,
                    "statsInboundDownlink": True,
                }
            }
            config["metrics"] = {"listen": "127.0.0.1:%d" % int(metrics_port)}
        return config

    def _write_config(
        self,
        server: Server,
        port: int,
        name: str,
        metrics_port: Optional[int] = None,
    ) -> Path:
        import json

        path = self.work_dir / name
        path.write_text(
            json.dumps(self.config_for(server, port, metrics_port), ensure_ascii=False),
            encoding="utf-8",
        )
        return path

    def validate(self, server: Server) -> None:
        exe = self.ensure()
        write(self.log, "Xray configuration validation: %s" % server.display_address)
        port = free_port()
        path = self._write_config(server, port, "check-%s.json" % uuid.uuid4().hex)
        try:
            result = subprocess.run(
                [str(exe), "run", "-test", "-c", str(path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=25,
                check=False,
            )
            if result.returncode != 0:
                output = result.stdout.decode("utf-8", "replace").strip()
                write(self.log, "Xray validation failed: %s" % (output[-1200:] or "unknown error"))
                raise EngineError("Xray rejected this server: " + (output[-1200:] or "unknown error"))
            write(self.log, "Xray configuration validation passed")
        except subprocess.TimeoutExpired as exc:
            write(self.log, "Xray configuration validation timed out")
            raise EngineError("Xray configuration check timed out") from exc
        finally:
            try:
                path.unlink()
            except OSError:
                pass

    def start(self, server: Server) -> XrayProcess:
        runtime = current_runtime()
        if runtime is not None:
            runtime.raise_if_closed()
        write(self.log, "Xray start requested: %s" % server.display_address)
        exe = self.ensure()
        self.validate(server)
        if runtime is not None:
            runtime.raise_if_closed()
        port = free_port()
        metrics_port = free_port()
        while metrics_port == port:
            metrics_port = free_port()
        config = self._write_config(
            server,
            port,
            "session-%s.json" % uuid.uuid4().hex,
            metrics_port=metrics_port,
        )
        log_path = self.work_dir / ("xray-%s.log" % uuid.uuid4().hex)
        log_handle = log_path.open("wb")
        kwargs: Dict[str, object] = {
            "stdout": log_handle,
            "stderr": subprocess.STDOUT,
        }
        if os.name == "nt":
            kwargs["creationflags"] = subprocess.CREATE_NO_WINDOW
        else:
            kwargs["start_new_session"] = True
        try:
            process = subprocess.Popen([str(exe), "run", "-c", str(config)], **kwargs)  # type: ignore[arg-type]
        except OSError as exc:
            log_handle.close()
            write(self.log, "Xray process launch failed: %s" % exc)
            raise EngineError("Could not start Xray: %s" % exc) from exc
        xray_process = XrayProcess(
            process,
            port,
            config,
            log_path,
            log_handle,
            metrics_port=metrics_port,
        )
        # Register immediately after Popen, not only after the inbound socket
        # is ready.  Otherwise closing the app during startup can lose the PID.
        registration_complete = runtime is None
        try:
            if runtime is not None:
                runtime.register(xray_process)
                registration_complete = True
            write(self.log, "Xray process started: pid=%s; local_port=%d" % (process.pid, port))
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                if runtime is not None:
                    runtime.raise_if_closed()
                if process.poll() is not None:
                    try:
                        if not log_handle.closed:
                            log_handle.flush()
                            detail = log_path.read_text(encoding="utf-8", errors="replace")[-1200:]
                        else:
                            detail = ""
                    except (OSError, ValueError):
                        detail = ""
                    write(self.log, "Xray stopped during startup: %s" % (detail or "no output"))
                    raise EngineError("Xray stopped during startup: " + detail)
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=0.3):
                        if runtime is not None:
                            runtime.raise_if_closed()
                        write(self.log, "Xray local inbound is reachable: local_port=%d" % port)
                        return xray_process
                except OSError:
                    if runtime is not None:
                        runtime.raise_if_closed()
                    time.sleep(0.15)
            write(self.log, "Xray local inbound did not open within 20 seconds")
            raise EngineError("Xray did not open its local port")
        except RuntimeClosed:
            if runtime is not None:
                runtime.unregister(xray_process)
            if registration_complete:
                xray_process.stop()
            # If registration itself failed, register() already stopped the
            # process and closed its log handle.
            raise
        except Exception:
            if runtime is not None:
                runtime.unregister(xray_process)
            xray_process.stop()
            raise
