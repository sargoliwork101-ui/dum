"""Modern Tkinter desktop front end for Arena Proxy.

The UI is intentionally dependency-free so it can be started with the Python
that ships with Windows.  Network and Xray work happens in worker threads;
Tk widgets are only touched by the main thread.
"""

from __future__ import annotations

import queue
import subprocess
import threading
import traceback
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Callable, Dict, List, Optional
from urllib.request import urlopen

try:
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk
except ImportError as exc:  # pragma: no cover - depends on the Python install
    tk = None  # type: ignore[assignment]
    filedialog = messagebox = ttk = None  # type: ignore[assignment]
    _TK_ERROR = exc
else:
    _TK_ERROR = None

from . import __version__
from .diagnostics import capture
from .http_client import download_list_with_mirrors
from .engine import (
    Browser,
    ClassicTunnel,
    EngineError,
    ProxyConnection,
    XrayManager,
    connect_server,
    find_browsers,
    launch_browser,
    test_server,
)
from .models import Server, Settings, TestResult
from .runtime import RuntimeRegistry, use_runtime
from .store import ServerStore, app_data_dir
from .system_proxy import SystemProxyManager, SystemProxyUnavailable


BG = "#0B1020"
PANEL = "#121B2E"
PANEL_2 = "#18243A"
PANEL_3 = "#202E47"
TEXT = "#EDF3FC"
MUTED = "#93A4BC"
ACCENT = "#55D6BE"
ACCENT_DARK = "#173F3D"
PURPLE = "#9A8CFF"
DANGER = "#FF7585"
WARNING = "#F4C86A"
BORDER = "#283753"


def _base_dir() -> Path:
    candidate = Path(__file__).resolve().parent.parent
    try:
        candidate.mkdir(parents=True, exist_ok=True)
        probe = candidate / ".arena-write-test"
        probe.write_text("ok", encoding="ascii")
        probe.unlink()
        return candidate
    except OSError:
        return app_data_dir()


class ArenaProxyApp:
    def __init__(self, root: "tk.Tk", system_proxy: Optional[SystemProxyManager] = None):
        self.root = root
        self.root.title("Arena Proxy  |  Python %s" % __version__)
        self.root.geometry("1280x820")
        self.root.minsize(1000, 680)
        self.root.configure(bg=BG)
        self.store = ServerStore(_base_dir())
        self.settings: Settings = self.store.settings
        self.events: queue.Queue = queue.Queue()
        self.current: Optional[ProxyConnection] = None
        self.system_proxy = system_proxy if system_proxy is not None else SystemProxyManager()
        self._system_proxy_token: Optional[int] = None
        self._system_proxy_error: Optional[str] = None
        self._current_target = "system"
        self._requested_target = "system"
        self.connection_target_var = tk.StringVar(value="system")
        self._connection_generation = 0
        self._closing = False
        self.current_url = ""
        self.selected_url = ""
        self._open_after_connect = False
        self.busy = False
        self.page = "dashboard"
        self.log_lines: List[str] = []
        self._runtime = RuntimeRegistry(on_error=self.log)
        self.log_widget = None
        self.tree = None
        self.row_urls: Dict[str, str] = {}
        self.details_labels: Dict[str, "tk.Label"] = {}
        self.dashboard_labels: Dict[str, "tk.Label"] = {}
        self.nav_buttons: Dict[str, "ttk.Button"] = {}
        self.connect_button = None
        self.disconnect_button = None
        self.test_button = None
        self.status_chip = None
        self.status_var = tk.StringVar(value="Ready")
        self.proxy_var = tk.StringVar(value="No active tunnel")
        self.xray = XrayManager(app_data_dir() / "xray", self.settings, self.log)
        self._configure_style()
        self._build_shell()
        self.show_page("dashboard")
        self.append_log("Arena Proxy Python %s is ready." % __version__)
        self.append_log("Legacy BAT is retained for advanced location and browser tools.")
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        self.root.after(100, self._poll_events)

    # ------------------------------------------------------------------ style
    def _configure_style(self) -> None:
        style = ttk.Style(self.root)
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        style.configure("TFrame", background=BG)
        style.configure("TLabel", background=BG, foreground=TEXT, font=("Segoe UI", 10))
        style.configure("TButton", font=("Segoe UI", 10, "bold"), padding=8)
        style.configure(
            "Accent.TButton",
            background=ACCENT,
            foreground="#08251F",
            bordercolor=ACCENT,
            focuscolor=ACCENT,
        )
        style.map("Accent.TButton", background=[("active", "#78E4D0")])
        style.configure(
            "Secondary.TButton",
            background=PANEL_3,
            foreground=TEXT,
            bordercolor=BORDER,
        )
        style.map("Secondary.TButton", background=[("active", "#2C3D5B")])
        style.configure(
            "Danger.TButton",
            background="#442433",
            foreground=DANGER,
            bordercolor="#633548",
        )
        style.configure(
            "TEntry",
            fieldbackground=PANEL_2,
            foreground=TEXT,
            bordercolor=BORDER,
            padding=7,
        )
        style.configure("TCombobox", fieldbackground=PANEL_2, foreground=TEXT, bordercolor=BORDER)
        style.configure(
            "Server.Treeview",
            background=PANEL,
            fieldbackground=PANEL,
            foreground=TEXT,
            rowheight=34,
            bordercolor=BORDER,
            font=("Segoe UI", 10),
        )
        style.configure(
            "Server.Treeview_heading",
            background=PANEL_2,
            foreground=MUTED,
            font=("Segoe UI", 9, "bold"),
            padding=8,
        )
        style.map("Server.Treeview", background=[("selected", "#284C55")])
        style.configure("TNotebook", background=BG, borderwidth=0)
        style.configure("TNotebook.Tab", background=PANEL_2, foreground=TEXT, padding=10)

    # ------------------------------------------------------------------ shell
    def _build_shell(self) -> None:
        header = tk.Frame(self.root, bg=PANEL, height=76)
        header.pack(fill="x", side="top")
        header.pack_propagate(False)
        logo = tk.Label(header, text="A", bg=ACCENT, fg="#08251F", font=("Segoe UI", 20, "bold"), width=3, height=2)
        logo.pack(side="left", padx=(22, 12), pady=14)
        title = tk.Frame(header, bg=PANEL)
        title.pack(side="left")
        tk.Label(title, text="Arena Proxy", bg=PANEL, fg=TEXT, font=("Segoe UI", 18, "bold")).pack(anchor="w")
        tk.Label(title, text="PYTHON  %s  /  PRIVATE LOCAL TUNNEL" % __version__, bg=PANEL, fg=MUTED, font=("Segoe UI", 9)).pack(anchor="w")
        self.status_chip = tk.Label(header, textvariable=self.status_var, bg=ACCENT_DARK, fg=ACCENT, font=("Segoe UI", 10, "bold"), padx=14, pady=7)
        self.status_chip.pack(side="right", padx=22)

        body = tk.Frame(self.root, bg=BG)
        body.pack(fill="both", expand=True)
        sidebar = tk.Frame(body, bg=PANEL, width=210)
        sidebar.pack(side="left", fill="y")
        sidebar.pack_propagate(False)
        tk.Label(sidebar, text="WORKSPACE", bg=PANEL, fg=MUTED, font=("Segoe UI", 9, "bold")).pack(anchor="w", padx=20, pady=(24, 10))
        for key, label in (
            ("dashboard", "Dashboard"),
            ("servers", "Servers"),
            ("settings", "Settings"),
            ("logs", "Activity log"),
        ):
            button = ttk.Button(sidebar, text=label, style="Secondary.TButton", command=lambda k=key: self.show_page(k))
            button.pack(fill="x", padx=14, pady=4)
            self.nav_buttons[key] = button
        tk.Frame(sidebar, bg=BORDER, height=1).pack(fill="x", padx=18, pady=18)
        ttk.Button(sidebar, text="+  Add server links", style="Accent.TButton", command=self.open_add_dialog).pack(fill="x", padx=14, pady=4)
        ttk.Button(sidebar, text="Open legacy version", style="Secondary.TButton", command=self.open_legacy).pack(fill="x", padx=14, pady=4)
        tk.Label(
            sidebar,
            text="Loopback tunnel\nSystem proxy managed",
            bg=PANEL,
            fg=MUTED,
            font=("Segoe UI", 9),
            justify="left",
        ).pack(anchor="w", padx=20, pady=20)

        self.content = tk.Frame(body, bg=BG)
        self.content.pack(side="left", fill="both", expand=True)
        footer = tk.Frame(self.root, bg=PANEL, height=34)
        footer.pack(fill="x", side="bottom")
        footer.pack_propagate(False)
        tk.Label(footer, textvariable=self.status_var, bg=PANEL, fg=MUTED, font=("Segoe UI", 9)).pack(side="left", padx=18)
        tk.Label(footer, textvariable=self.proxy_var, bg=PANEL, fg=ACCENT, font=("Segoe UI", 9)).pack(side="right", padx=18)

    def _clear_content(self) -> None:
        for child in self.content.winfo_children():
            child.destroy()
        self.tree = None
        self.row_urls = {}
        self.details_labels = {}
        self.dashboard_labels = {}
        self.log_widget = None
        self.connect_button = None
        self.disconnect_button = None
        self.test_button = None

    def show_page(self, page: str) -> None:
        self.page = page
        self._clear_content()
        for key, button in self.nav_buttons.items():
            button.configure(style="Accent.TButton" if key == page else "Secondary.TButton")
        if page == "dashboard":
            self._build_dashboard()
        elif page == "servers":
            self._build_servers()
        elif page == "settings":
            self._build_settings()
        else:
            self._build_logs()

    # --------------------------------------------------------------- widgets
    @staticmethod
    def _card(parent: "tk.Frame", pad: int = 20) -> "tk.Frame":
        card = tk.Frame(parent, bg=PANEL, highlightbackground=BORDER, highlightthickness=1)
        card.pack(fill="x", padx=24, pady=(0, 16))
        inner = tk.Frame(card, bg=PANEL)
        inner.pack(fill="both", expand=True, padx=pad, pady=pad)
        return inner

    @staticmethod
    def _section(parent: "tk.Frame", title: str, subtitle: str = "") -> "tk.Frame":
        frame = tk.Frame(parent, bg=BG)
        frame.pack(fill="x", padx=24, pady=(18, 8))
        tk.Label(frame, text=title, bg=BG, fg=TEXT, font=("Segoe UI", 17, "bold")).pack(anchor="w")
        if subtitle:
            tk.Label(frame, text=subtitle, bg=BG, fg=MUTED, font=("Segoe UI", 10)).pack(anchor="w", pady=(3, 0))
        return frame

    def _button(self, parent: "tk.Frame", text: str, command: Callable, style: str = "Secondary.TButton") -> "ttk.Button":
        return ttk.Button(parent, text=text, command=command, style=style)

    def _metric(self, parent: "tk.Frame", title: str, value: str, color: str = TEXT) -> None:
        card = tk.Frame(parent, bg=PANEL, highlightbackground=BORDER, highlightthickness=1)
        card.pack(side="left", fill="both", expand=True, padx=(0, 12))
        tk.Label(card, text=title.upper(), bg=PANEL, fg=MUTED, font=("Segoe UI", 9, "bold")).pack(anchor="w", padx=16, pady=(14, 4))
        tk.Label(card, text=value, bg=PANEL, fg=color, font=("Segoe UI", 18, "bold")).pack(anchor="w", padx=16, pady=(0, 14))

    # -------------------------------------------------------------- dashboard
    def _build_dashboard(self) -> None:
        self._section(self.content, "Connection center", "One stable server for the browser. System proxy is restored on disconnect.")
        hero = self._card(self.content, 24)
        tk.Label(hero, text="CURRENT CONNECTION", bg=PANEL, fg=ACCENT, font=("Segoe UI", 9, "bold")).pack(anchor="w")
        self.dashboard_labels["status"] = tk.Label(hero, text="Ready when you are", bg=PANEL, fg=TEXT, font=("Segoe UI", 25, "bold"))
        self.dashboard_labels["status"].pack(anchor="w", pady=(8, 4))
        self.dashboard_labels["server"] = tk.Label(hero, text="Select a server to begin", bg=PANEL, fg=MUTED, font=("Segoe UI", 11))
        self.dashboard_labels["server"].pack(anchor="w")
        self.dashboard_labels["proxy"] = tk.Label(hero, text="No active tunnel", bg=PANEL, fg=MUTED, font=("Segoe UI", 10))
        self.dashboard_labels["proxy"].pack(anchor="w", pady=(5, 10))
        target_row = tk.Frame(hero, bg=PANEL)
        target_row.pack(fill="x", pady=(0, 14))
        tk.Label(
            target_row, text="Connection destination", bg=PANEL, fg=MUTED,
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")
        self.destination_combo = ttk.Combobox(
            target_row,
            textvariable=self.connection_target_var,
            values=["browser", "system", "both"],
            state="readonly",
            width=18,
        )
        self.destination_combo.pack(side="left", padx=8)
        actions = tk.Frame(hero, bg=PANEL)
        actions.pack(fill="x")
        self.connect_button = self._button(actions, "Connect selected", self.connect_selected, "Accent.TButton")
        self.connect_button.pack(side="left", padx=(0, 8))
        self.disconnect_button = self._button(actions, "Disconnect", self.disconnect, "Danger.TButton")
        self.disconnect_button.pack(side="left", padx=8)
        self.test_button = self._button(actions, "Test selected", self.test_selected)
        self.test_button.pack(side="left", padx=8)
        ttk.Button(actions, text="Open browser", style="Secondary.TButton", command=self.open_browser).pack(side="left", padx=8)

        metrics = tk.Frame(self.content, bg=BG)
        metrics.pack(fill="x", padx=24, pady=(0, 16))
        self._metric(metrics, "Saved servers", str(len(self.store.servers)))
        self._metric(metrics, "Working", str(len(self.store.working())), ACCENT)
        self._metric(metrics, "Engine", "Xray ready" if self.xray._exe else "On demand", PURPLE)
        self._metric(metrics, "Last ping", self._last_ping_text(), WARNING)

        quick = self._card(self.content)
        tk.Label(quick, text="QUICK START", bg=PANEL, fg=PURPLE, font=("Segoe UI", 9, "bold")).pack(anchor="w")
        tk.Label(
            quick,
            text="1. Add a share link or HTTP/SOCKS URL     2. Test it     3. Connect and open your browser",
            bg=PANEL,
            fg=TEXT,
            font=("Segoe UI", 11),
        ).pack(anchor="w", pady=(10, 14))
        row = tk.Frame(quick, bg=PANEL)
        row.pack(fill="x")
        ttk.Button(row, text="Add links", style="Accent.TButton", command=self.open_add_dialog).pack(side="left", padx=(0, 8))
        ttk.Button(row, text="View servers", style="Secondary.TButton", command=lambda: self.show_page("servers")).pack(side="left", padx=8)
        ttk.Button(row, text="Import list URL", style="Secondary.TButton", command=self.open_import_dialog).pack(side="left", padx=8)

        note = tk.Frame(self.content, bg=PANEL_2, highlightbackground=BORDER, highlightthickness=1)
        note.pack(fill="x", padx=24, pady=(0, 20))
        tk.Label(
            note,
            text="Security note: public proxies are not private. Use them only for the intended test site;\nnever enter banking details or important passwords through a free proxy.",
            bg=PANEL_2,
            fg=WARNING,
            font=("Segoe UI", 10),
            justify="left",
        ).pack(anchor="w", padx=18, pady=14)
        self._refresh_dashboard()

    def _last_ping_text(self) -> str:
        good = [item for item in self.store.servers.values() if item.ping < 99999]
        return "%d ms" % min((item.ping for item in good), default=0) if good else "—"

    def _refresh_dashboard(self) -> None:
        if not self.dashboard_labels:
            return
        if self.current is not None:
            if self._system_proxy_error:
                self.dashboard_labels["status"].configure(text="Local tunnel", fg=WARNING)
                self.dashboard_labels["server"].configure(text=self.current.server.name + " · system proxy unavailable")
            else:
                self.dashboard_labels["status"].configure(text="Connected", fg=ACCENT)
                self.dashboard_labels["server"].configure(text=self.current.server.name)
            self.dashboard_labels["proxy"].configure(text=self.current.proxy_url + "  ·  loopback only")
        else:
            self.dashboard_labels["status"].configure(text="Ready when you are", fg=TEXT)
            selected = self.store.get(self.selected_url) if self.selected_url else None
            self.dashboard_labels["server"].configure(text=selected.name if selected else "Select a server to begin")
            self.dashboard_labels["proxy"].configure(text="No active tunnel")

    # ---------------------------------------------------------------- servers
    def _build_servers(self) -> None:
        self._section(self.content, "Servers", "Saved links, ping results and connection state in one place.")
        toolbar = tk.Frame(self.content, bg=BG)
        toolbar.pack(fill="x", padx=24, pady=(0, 12))
        for text, command, style in (
            ("+ Add links", self.open_add_dialog, "Accent.TButton"),
            ("Import list", self.open_import_dialog, "Secondary.TButton"),
            ("Test all", self.test_all, "Secondary.TButton"),
            ("Refresh", lambda: (self.store.load(), self.refresh_server_table()), "Secondary.TButton"),
            ("Remove", self.remove_selected, "Danger.TButton"),
        ):
            self._button(toolbar, text, command, style).pack(side="left", padx=(0, 8))
        body = tk.Frame(self.content, bg=BG)
        body.pack(fill="both", expand=True, padx=24, pady=(0, 20))
        table_card = tk.Frame(body, bg=PANEL, highlightbackground=BORDER, highlightthickness=1)
        table_card.pack(side="left", fill="both", expand=True)
        self.tree = ttk.Treeview(
            table_card,
            columns=("name", "protocol", "address", "ping", "status"),
            show="headings",
            style="Server.Treeview",
            selectmode="browse",
        )
        for column, title, width in (
            ("name", "Server", 210),
            ("protocol", "Protocol", 150),
            ("address", "Address", 190),
            ("ping", "Ping", 80),
            ("status", "Status", 110),
        ):
            self.tree.heading(column, text=title)
            self.tree.column(column, width=width, anchor="w")
        self.tree.pack(side="left", fill="both", expand=True)
        scroll = ttk.Scrollbar(table_card, orient="vertical", command=self.tree.yview)
        scroll.pack(side="right", fill="y")
        self.tree.configure(yscrollcommand=scroll.set)
        horizontal = ttk.Scrollbar(table_card, orient="horizontal", command=self.tree.xview)
        horizontal.pack(side="bottom", fill="x")
        self.tree.configure(xscrollcommand=horizontal.set)
        self.tree.tag_configure("working", background="#173B36", foreground=ACCENT)
        self.tree.tag_configure("failed", background="#3B2430", foreground=DANGER)
        self.tree.tag_configure("unchecked", background=PANEL, foreground=MUTED)
        self.tree.bind("<<TreeviewSelect>>", self._server_selected)
        self.tree.bind("<Double-1>", lambda _event: self.connect_selected())

        details = tk.Frame(body, bg=PANEL, width=285, highlightbackground=BORDER, highlightthickness=1)
        details.pack(side="right", fill="y", padx=(14, 0))
        details.pack_propagate(False)
        tk.Label(details, text="SELECTED SERVER", bg=PANEL, fg=PURPLE, font=("Segoe UI", 9, "bold")).pack(anchor="w", padx=18, pady=(18, 12))
        for key, title in (("name", "Server"), ("protocol", "Protocol"), ("address", "Address"), ("ping", "Ping"), ("status", "Status")):
            tk.Label(details, text=title.upper(), bg=PANEL, fg=MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w", padx=18)
            label = tk.Label(details, text="—", bg=PANEL, fg=TEXT, font=("Segoe UI", 11), wraplength=245, justify="left")
            label.pack(anchor="w", padx=18, pady=(2, 10))
            self.details_labels[key] = label
        ttk.Button(details, text="Connect", style="Accent.TButton", command=self.connect_selected).pack(fill="x", padx=18, pady=(8, 6))
        ttk.Button(details, text="Test connection", style="Secondary.TButton", command=self.test_selected).pack(fill="x", padx=18, pady=6)
        self.refresh_server_table()

    def refresh_server_table(self) -> None:
        if self.tree is None:
            return
        children = self.tree.get_children()
        if children:
            self.tree.delete(*children)
        self.row_urls = {}
        if not self.selected_url:
            working = self.store.working()
            if working:
                self.selected_url = working[0].url
        for index, server in enumerate(self.store.all()):
            ping = "—" if server.ping >= 99999 else "%d ms" % server.ping
            status = server.status if server.status != "unchecked" else "not tested"
            iid = str(index)
            self.row_urls[iid] = server.url
            self.tree.insert(
                "",
                "end",
                iid=iid,
                values=(server.name, server.protocol_label, server.display_address, ping, status),
                tags=(server.status,),
            )
        selected_iid = self._row_for_url(self.selected_url)
        if selected_iid:
            self.tree.selection_set(selected_iid)
            self.tree.focus(selected_iid)
        self._server_selected(None)
        self._refresh_dashboard()

    def _row_for_url(self, url: str) -> str:
        return next((iid for iid, candidate in self.row_urls.items() if candidate == url), "")

    def _server_selected(self, _event) -> None:
        if self.tree is None:
            return
        selection = self.tree.selection()
        if selection:
            self.selected_url = self.row_urls.get(selection[0], "")
        server = self.store.get(self.selected_url)
        if server is None:
            return
        values = {
            "name": server.name,
            "protocol": server.protocol_label,
            "address": server.display_address,
            "ping": "—" if server.ping >= 99999 else "%d ms" % server.ping,
            "status": server.status,
        }
        for key, label in self.details_labels.items():
            label.configure(text=values.get(key, "—"))
        self._refresh_dashboard()

    def _selected_server(self) -> Optional[Server]:
        if self.tree is not None:
            selection = self.tree.selection()
            if selection:
                self.selected_url = self.row_urls.get(selection[0], "")
        return self.store.get(self.selected_url)

    def remove_selected(self) -> None:
        server = self._selected_server()
        if server is None:
            messagebox.showinfo("Arena Proxy", "Select a server first.")
            return
        if not messagebox.askyesno("Remove server", "Remove %s from the saved list?" % server.name):
            return
        if self.current_url == server.url:
            self.disconnect()
        self.store.remove(server.url)
        self.selected_url = ""
        self.refresh_server_table()
        self.append_log("Removed %s." % server.name)

    # ---------------------------------------------------------------- dialogs
    def open_add_dialog(self) -> None:
        dialog = tk.Toplevel(self.root)
        dialog.title("Add server links")
        dialog.geometry("720x500")
        dialog.configure(bg=BG)
        dialog.transient(self.root)
        dialog.grab_set()
        tk.Label(dialog, text="Paste one link per line", bg=BG, fg=TEXT, font=("Segoe UI", 16, "bold")).pack(anchor="w", padx=22, pady=(20, 4))
        tk.Label(
            dialog,
            text="VLESS, VMess, Trojan, Shadowsocks, Hysteria2, HTTP and SOCKS5 are accepted.\nBase64-encoded lists are supported too.",
            bg=BG,
            fg=MUTED,
            font=("Segoe UI", 10),
            justify="left",
        ).pack(anchor="w", padx=22, pady=(0, 14))
        text = tk.Text(dialog, wrap="word", bg=PANEL_2, fg=TEXT, insertbackground=TEXT, font=("Consolas", 10), padx=12, pady=12)
        text.pack(fill="both", expand=True, padx=22, pady=(0, 12))
        own = tk.BooleanVar(value=False)
        tk.Checkbutton(
            dialog,
            text="These are my own configs (allow private classic proxies)",
            variable=own,
            bg=BG,
            fg=MUTED,
            selectcolor=PANEL_2,
            activebackground=BG,
            activeforeground=TEXT,
        ).pack(anchor="w", padx=22, pady=(0, 12))

        def read_file() -> None:
            path = filedialog.askopenfilename(title="Open links file")
            if path:
                try:
                    text.delete("1.0", "end")
                    text.insert("1.0", Path(path).read_text(encoding="utf-8-sig", errors="replace"))
                except OSError as exc:
                    messagebox.showerror("Arena Proxy", str(exc), parent=dialog)

        def add() -> None:
            added, errors = self.store.add_text(text.get("1.0", "end"), own=own.get())
            if errors:
                messagebox.showwarning("Some links were not added", "\n".join(errors[:8]), parent=dialog)
            if not added and not errors:
                messagebox.showinfo("Arena Proxy", "No supported links were found.", parent=dialog)
                return
            dialog.destroy()
            self.selected_url = added[0].url if added else self.selected_url
            self.refresh_server_table()
            self.append_log("Added %d server link(s); %d invalid." % (len(added), len(errors)))

        buttons = tk.Frame(dialog, bg=BG)
        buttons.pack(fill="x", padx=22, pady=(0, 20))
        ttk.Button(buttons, text="Open file…", style="Secondary.TButton", command=read_file).pack(side="left")
        ttk.Button(buttons, text="Cancel", style="Secondary.TButton", command=dialog.destroy).pack(side="right", padx=(8, 0))
        ttk.Button(buttons, text="Add links", style="Accent.TButton", command=add).pack(side="right")

    def open_import_dialog(self) -> None:
        dialog = tk.Toplevel(self.root)
        dialog.title("Import a public list")
        dialog.geometry("650x220")
        dialog.configure(bg=BG)
        dialog.transient(self.root)
        dialog.grab_set()
        tk.Label(dialog, text="List URL", bg=BG, fg=TEXT, font=("Segoe UI", 13, "bold")).pack(anchor="w", padx=22, pady=(22, 8))
        url_var = tk.StringVar()
        entry = ttk.Entry(dialog, textvariable=url_var)
        entry.pack(fill="x", padx=22, pady=(0, 16))
        entry.focus_set()
        tk.Label(dialog, text="The list is downloaded once and parsed with the same whitelist.", bg=BG, fg=MUTED).pack(anchor="w", padx=22)

        def import_url() -> None:
            url = url_var.get().strip()
            if not url.startswith(("http://", "https://")):
                messagebox.showerror("Arena Proxy", "Enter an HTTP(S) list URL.", parent=dialog)
                return
            dialog.destroy()
            self.status_var.set("Downloading list…")

            def download() -> List[Server]:
                raw = download_list_with_mirrors(
                    url,
                    timeout=30,
                    max_bytes=5 * 1024 * 1024,
                    attempts=2,
                    opener=urlopen,
                    headers={"User-Agent": "Arena-Proxy-Python/9.0"},
                )
                added, errors = self.store.add_text(raw.decode("utf-8", "replace"))
                if errors:
                    self.log("Skipped %d invalid list entries." % len(errors))
                return added

            def done(added: List[Server]) -> None:
                self.status_var.set("Ready")
                self.refresh_server_table()
                self.append_log("Imported %d server link(s) from %s." % (len(added), url))

            self._run_worker(download, done)

        ttk.Button(dialog, text="Import", style="Accent.TButton", command=import_url).pack(side="right", padx=22, pady=20)
        ttk.Button(dialog, text="Cancel", style="Secondary.TButton", command=dialog.destroy).pack(side="right", padx=(0, 8), pady=20)

    # --------------------------------------------------------------- settings
    def _build_settings(self) -> None:
        self._section(self.content, "Settings", "Connection targets, test behavior and local engine paths.")
        card = self._card(self.content, 22)
        card.columnconfigure(1, weight=1)
        self.setting_vars: Dict[str, "tk.StringVar"] = {}
        fields = (
            ("target_url", "Browser target URL", self.settings.target_url),
            ("test_url", "Connectivity test URL", self.settings.test_url),
            ("fallback_test_urls", "Fallback test URLs (comma separated)", self.settings.fallback_test_urls),
            ("timeout", "Timeout (seconds)", str(self.settings.timeout)),
            ("workers", "Parallel tests", str(self.settings.workers)),
            ("xray_path", "Xray executable (optional)", self.settings.xray_path),
        )
        for row, (key, title, value) in enumerate(fields):
            tk.Label(card, text=title, bg=PANEL, fg=MUTED, font=("Segoe UI", 10)).grid(row=row, column=0, sticky="w", padx=(0, 18), pady=8)
            variable = tk.StringVar(value=value)
            self.setting_vars[key] = variable
            ttk.Entry(card, textvariable=variable).grid(row=row, column=1, sticky="ew", pady=8)
        browsers = ["auto"] + [item.name for item in find_browsers()]
        tk.Label(card, text="Browser", bg=PANEL, fg=MUTED).grid(row=len(fields), column=0, sticky="w", padx=(0, 18), pady=8)
        browser_var = tk.StringVar(value=self.settings.browser)
        self.setting_vars["browser"] = browser_var
        ttk.Combobox(card, textvariable=browser_var, values=browsers, state="readonly").grid(row=len(fields), column=1, sticky="ew", pady=8)
        ttk.Button(card, text="Choose Xray…", style="Secondary.TButton", command=self.choose_xray).grid(row=len(fields) - 1, column=2, padx=(8, 0), pady=8)

        options = tk.Frame(card, bg=PANEL)
        options.grid(row=len(fields) + 1, column=0, columnspan=3, sticky="w", pady=(14, 8))
        self.option_vars: Dict[str, "tk.BooleanVar"] = {}
        for key, title in (
            ("auto_connect", "Open the browser after connecting"),
            ("scan_v2ray", "Prefer Xray servers during scans"),
            ("scan_classic", "Include HTTP/SOCKS servers during scans"),
        ):
            variable = tk.BooleanVar(value=getattr(self.settings, key))
            self.option_vars[key] = variable
            tk.Checkbutton(options, text=title, variable=variable, bg=PANEL, fg=TEXT, selectcolor=PANEL_2, activebackground=PANEL, activeforeground=TEXT).pack(anchor="w", pady=3)
        buttons = tk.Frame(card, bg=PANEL)
        buttons.grid(row=len(fields) + 2, column=0, columnspan=3, sticky="ew", pady=(18, 0))
        ttk.Button(buttons, text="Save settings", style="Accent.TButton", command=self.save_settings).pack(side="left")
        ttk.Button(buttons, text="Open legacy version", style="Secondary.TButton", command=self.open_legacy).pack(side="left", padx=8)
        ttk.Button(buttons, text="Open data folder", style="Secondary.TButton", command=self.open_data_folder).pack(side="left", padx=8)
        tk.Label(
            card,
            text="Xray is downloaded only when an Xray server is first used. Its archive is SHA-256 checked.\nThe legacy BAT remains available for location changing and advanced browser verification.",
            bg=PANEL,
            fg=MUTED,
            font=("Segoe UI", 10),
            justify="left",
        ).grid(row=len(fields) + 3, column=0, columnspan=3, sticky="w", pady=(20, 0))

    def choose_xray(self) -> None:
        path = filedialog.askopenfilename(title="Choose xray executable")
        if path:
            self.setting_vars["xray_path"].set(path)

    def save_settings(self) -> None:
        try:
            values = {key: variable.get() for key, variable in self.setting_vars.items()}
            self.settings.target_url = values["target_url"]
            self.settings.test_url = values["test_url"]
            self.settings.fallback_test_urls = values["fallback_test_urls"]
            self.settings.timeout = int(values["timeout"])
            self.settings.workers = int(values["workers"])
            self.settings.browser = values["browser"]
            self.settings.xray_path = values["xray_path"]
            for key, variable in self.option_vars.items():
                setattr(self.settings, key, variable.get())
            self.settings.normalized()
            self.store.save_settings()
            self.xray.settings = self.settings
            self.append_log("Settings saved.")
            messagebox.showinfo("Arena Proxy", "Settings saved.", parent=self.root)
        except (ValueError, OSError) as exc:
            messagebox.showerror("Arena Proxy", str(exc), parent=self.root)

    def open_data_folder(self) -> None:
        path = app_data_dir()
        path.mkdir(parents=True, exist_ok=True)
        if os_name() == "nt":
            subprocess.Popen(["explorer.exe", str(path)])
        else:
            subprocess.Popen(["xdg-open", str(path)])

    def open_legacy(self) -> None:
        legacy = _base_dir() / "My-Proxy-v8.8.bat"
        if not legacy.is_file():
            messagebox.showerror("Arena Proxy", "The legacy BAT file was not found.", parent=self.root)
            return
        if os_name() == "nt":
            subprocess.Popen(["cmd", "/c", "start", "", str(legacy)])
        else:
            messagebox.showinfo("Arena Proxy", "The legacy version is a Windows BAT file: %s" % legacy, parent=self.root)
        self.append_log("Opened the legacy BAT version.")

    # ------------------------------------------------------------------- logs
    def _build_logs(self) -> None:
        self._section(self.content, "Activity log", "Connection, parser and engine events.")
        card = tk.Frame(self.content, bg=PANEL, highlightbackground=BORDER, highlightthickness=1)
        card.pack(fill="both", expand=True, padx=24, pady=(0, 20))
        self.log_widget = tk.Text(card, wrap="word", bg="#0E1626", fg=TEXT, insertbackground=TEXT, font=("Consolas", 10), padx=14, pady=14)
        self.log_widget.pack(side="left", fill="both", expand=True)
        scroll = ttk.Scrollbar(card, orient="vertical", command=self.log_widget.yview)
        scroll.pack(side="right", fill="y")
        self.log_widget.configure(yscrollcommand=scroll.set)
        for line in self.log_lines[-500:]:
            self.log_widget.insert("end", line + "\n")
        self.log_widget.configure(state="disabled")
        toolbar = tk.Frame(self.content, bg=BG)
        toolbar.pack(fill="x", padx=24, pady=(0, 20))
        ttk.Button(toolbar, text="Clear log", style="Secondary.TButton", command=self.clear_log).pack(side="left")
        ttk.Button(toolbar, text="Save log…", style="Secondary.TButton", command=self.save_log).pack(side="left", padx=8)

    def append_log(self, message: str) -> None:
        import datetime

        line = "%s  %s" % (datetime.datetime.now().strftime("%H:%M:%S"), message)
        self.log_lines.append(line)
        if len(self.log_lines) > 1000:
            del self.log_lines[:200]
        if self.log_widget is not None:
            self.log_widget.configure(state="normal")
            self.log_widget.insert("end", line + "\n")
            self.log_widget.see("end")
            self.log_widget.configure(state="disabled")

    def clear_log(self) -> None:
        self.log_lines.clear()
        if self.log_widget is not None:
            self.log_widget.configure(state="normal")
            self.log_widget.delete("1.0", "end")
            self.log_widget.configure(state="disabled")

    def save_log(self) -> None:
        path = filedialog.asksaveasfilename(defaultextension=".txt", initialfile="arena-proxy.log")
        if path:
            Path(path).write_text("\n".join(self.log_lines), encoding="utf-8")

    # -------------------------------------------------------------- background
    def log(self, message: str) -> None:
        self.events.put(("log", message))

    def _run_worker(self, function: Callable, done: Callable) -> None:
        def run() -> None:
            try:
                with use_runtime(getattr(self, "_runtime", None)):
                    result = function()
            except Exception as exc:  # surfaced in the UI, never in a silent thread
                self.events.put(("error", done, exc, traceback.format_exc()))
            else:
                if self._closing and isinstance(result, ProxyConnection):
                    result.close()
                self.events.put(("done", done, result, None))

        threading.Thread(target=run, daemon=True).start()

    def _poll_events(self) -> None:
        if self._closing:
            # A worker may finish while Tk is being destroyed.  Do not run UI
            # callbacks after close; close any late tunnel instead.
            while True:
                try:
                    event = self.events.get_nowait()
                except queue.Empty:
                    break
                if event[0] == "done" and isinstance(event[2], ProxyConnection):
                    event[2].close()
            return
        try:
            while True:
                event = self.events.get_nowait()
                kind = event[0]
                if kind == "log":
                    self.append_log(event[1])
                elif kind == "error":
                    _kind, done, exc, trace = event
                    self.busy = False
                    self._open_after_connect = False
                    self.status_var.set("Ready")
                    self.append_log("Error: %s" % exc)
                    messagebox.showerror("Arena Proxy", str(exc), parent=self.root)
                elif kind == "done":
                    _kind, done, result, _trace = event
                    done(result)
                elif kind == "test_result":
                    _kind, server, result = event
                    self._apply_test_result(server, result)
                elif kind == "all_done":
                    self.busy = False
                    self.status_var.set("Ready")
                    self.refresh_server_table()
        except queue.Empty:
            pass
        if self.root.winfo_exists():
            self.root.after(100, self._poll_events)

    def _set_busy(self, busy: bool, text: str = "Working…") -> None:
        self.busy = busy
        self.status_var.set(text if busy else "Ready")

    # ------------------------------------------------------------------- tests
    def _test_server(self, server: Server):
        with use_runtime(getattr(self, "_runtime", None)):
            with capture(self.log):
                return test_server(server, self.settings, self.xray)

    def test_selected(self) -> None:
        if self.busy:
            return
        server = self._selected_server()
        if server is None:
            self.show_page("servers")
            server = self._selected_server()
        if server is None:
            messagebox.showinfo("Arena Proxy", "Add or select a server first.", parent=self.root)
            return
        self._set_busy(True, "Testing %s…" % server.display_address)
        self.append_log("Testing %s through %s." % (server.name, settings_test_url(self.settings)))
        self._run_worker(lambda: self._test_server(server), lambda result: self._test_done(server, result))

    def _test_done(self, server: Server, result: TestResult) -> None:
        self._set_busy(False)
        self._apply_test_result(server, result)
        self.refresh_server_table()
        self.append_log("%s: %s" % (server.name, result.message or ("working" if result.ok else "failed")))

    def _apply_test_result(self, server: Server, result: TestResult) -> None:
        self.store.mark_result(server, result.ping_ms, result.ok, result.message)
        row = self._row_for_url(server.url) if self.tree is not None else ""
        if row:
            self.tree.item(row, values=(server.name, server.protocol_label, server.display_address, "—" if not result.ok else "%d ms" % result.ping_ms, server.status), tags=(server.status,))
        self._refresh_dashboard()

    def test_all(self) -> None:
        if self.busy:
            return
        servers = [
            server
            for server in self.store.all()
            if (server.kind == "xray" and self.settings.scan_v2ray)
            or (server.kind != "xray" and self.settings.scan_classic)
        ]
        if self.settings.scan_v2ray:
            servers.sort(key=lambda server: (0 if server.kind == "xray" else 1, server.ping, server.url))
        if not servers:
            messagebox.showinfo("Arena Proxy", "No servers match the enabled scan types.", parent=self.root)
            return
        self._set_busy(True, "Testing %d server(s)…" % len(servers))
        self.append_log("Testing all saved servers with up to %d workers." % self.settings.workers)

        def run() -> None:
            with ThreadPoolExecutor(max_workers=self.settings.workers) as pool:
                futures = {pool.submit(self._test_server, server): server for server in servers}
                for future in as_completed(futures):
                    server = futures[future]
                    try:
                        result = future.result()
                    except Exception as exc:
                        result = TestResult(False, message=str(exc))
                    self.events.put(("test_result", server, result))
            self.events.put(("all_done",))

        threading.Thread(target=run, daemon=True).start()

    # --------------------------------------------------------------- connecting
    def _connect_server(self, server: Server):
        self.log("Connect requested: %s" % server.display_address)
        with capture(self.log):
            return connect_server(server, self.settings, self.xray)

    def connect_selected(self, open_after_connect: Optional[bool] = None) -> None:
        if self._closing:
            return
        if self.busy:
            self._open_after_connect = False
            return
        if self.current is not None and not getattr(self.current, "is_alive", True):
            self.disconnect()
        server = self._selected_server()
        if server is None:
            self.show_page("servers")
            server = self._selected_server()
        if server is None:
            self._open_after_connect = False
            messagebox.showinfo("Arena Proxy", "Add or select a server first.", parent=self.root)
            return
        if self.current is not None and self.current_url == server.url:
            selected_target = self.connection_target_var.get()
            if selected_target == self._current_target:
                # Opening an already-active connection always asks for a browser.
                self.open_browser()
                return
            # A different destination is an explicit reconnect request, not an
            # implicit browser launch on the old connection.
        if self.current is not None and self.current_url != server.url:
            if not messagebox.askyesno("Switch server", "Disconnect the current server and use %s?" % server.name, parent=self.root):
                self._open_after_connect = False
                return
        target = self.connection_target_var.get()
        if target not in {"browser", "system", "both"}:
            messagebox.showwarning(
                "Arena Proxy", "Choose browser, system or both as the connection destination.",
                parent=self.root,
            )
            return
        self._requested_target = target
        self._open_after_connect = (
            target in {"browser", "both"}
            if open_after_connect is None
            else bool(open_after_connect)
        )
        self._set_busy(True, "Connecting to %s…" % server.display_address)
        self.append_log(
            "Starting %s (%s); destination=%s."
            % (server.name, server.protocol_label, target)
        )
        generation = self._connection_generation
        self._run_worker(
            lambda: self._connect_server(server),
            lambda result: self._connection_ready(result, generation, target),
        )

    def _connection_ready(
        self,
        connection: ProxyConnection,
        generation: Optional[int] = None,
        target: str = "system",
    ) -> None:
        if target not in {"browser", "system", "both"}:
            connection.close()
            messagebox.showerror("Arena Proxy", "Unknown connection destination.", parent=self.root)
            return
        if self._closing or (generation is not None and generation != self._connection_generation):
            connection.close()
            return
        self._set_busy(False)
        previous = self.current
        proxy_warning = ""
        proxy_token: Optional[int] = None
        try:
            if target == "browser":
                # Browser-only mode must not leave the OS proxy pointed at a
                # previous tunnel.  Restore it before installing this one.
                previous_token = self._system_proxy_token
                if previous_token is not None and not self._restore_system_proxy(previous_token):
                    raise EngineError("Could not restore the previous system proxy")
                self._system_proxy_error = None
            else:
                proxy_token = self.system_proxy.activate(connection.proxy_url)
        except SystemProxyUnavailable as exc:
            if target == "browser" or (previous is not None and self._system_proxy_token is not None):
                connection.close()
                messagebox.showerror("Arena Proxy", "Could not configure system proxy: %s" % exc, parent=self.root)
                return
            proxy_token = None
            try:
                self.system_proxy.close()
            except Exception as cleanup_exc:
                self.append_log("Could not clean up system proxy after unavailable backend: %s" % cleanup_exc)
            proxy_warning = "System proxy unavailable: %s. Local tunnel only; browser not opened." % exc
            self._system_proxy_error = proxy_warning
            self.append_log(proxy_warning)
        except Exception as exc:
            connection.close()
            if previous is None and target != "browser":
                try:
                    self.system_proxy.close()
                except Exception as cleanup_exc:
                    self.append_log("Could not restore system proxy after a failed connection: %s" % cleanup_exc)
            messagebox.showerror("Arena Proxy", "Could not configure system proxy: %s" % exc, parent=self.root)
            return
        else:
            self._system_proxy_error = None
        if previous is not None and previous is not connection:
            try:
                previous.close()
            finally:
                runtime = getattr(self, "_runtime", None)
                if runtime is not None:
                    runtime.unregister(previous)
        self.current = connection
        self._system_proxy_token = proxy_token
        self._current_target = target
        self.connection_target_var.set(target)
        self.current_url = connection.server.url
        self.proxy_var.set(connection.proxy_url)
        self.append_log(
            "Connected: %s at %s; destination=%s"
            % (connection.server.name, connection.proxy_url, target)
        )
        if proxy_warning:
            self.status_var.set("Local tunnel; system proxy unavailable")
            self._open_after_connect = False
            self._refresh_dashboard()
            return
        if target != "browser":
            self._system_proxy_error = None
            self.append_log("System proxy enabled through the local HTTP bridge.")
        self.status_var.set("Connected")
        self._refresh_dashboard()
        # The explicit destination controls the normal flow.  The saved
        # auto-connect option remains a request to open a browser, but
        # open_browser() still asks the user which browser to use.
        should_open = (
            self.settings.auto_connect
            or self._open_after_connect
            or target in {"browser", "both"}
        )
        self._open_after_connect = False
        if should_open:
            self.open_browser()

    def _restore_system_proxy(self, token: Optional[int]) -> bool:
        if token is None:
            try:
                self.system_proxy.close()
            except Exception as exc:
                self.append_log("Could not restore system proxy settings: %s" % exc)
                return False
            return True
        try:
            self.system_proxy.restore(token)
        except Exception as exc:
            self.append_log("Could not restore system proxy settings: %s" % exc)
            return False
        if self._system_proxy_token == token:
            self._system_proxy_token = None
        return True

    def disconnect(self) -> None:
        self._connection_generation += 1
        self._open_after_connect = False
        current = self.current
        token = self._system_proxy_token
        self.current = None
        self.current_url = ""
        try:
            if current is not None:
                try:
                    current.close()
                finally:
                    runtime = getattr(self, "_runtime", None)
                    if runtime is not None:
                        runtime.unregister(current)
        finally:
            restored = self._restore_system_proxy(token)
            try:
                # A stale token must not leave the OS pointing at a dead
                # loopback bridge; close() restores the saved snapshot too.
                self.system_proxy.close()
            except Exception as exc:
                restored = False
                self.append_log("Could not restore system proxy during disconnect: %s" % exc)
            else:
                if self._system_proxy_token is not None:
                    self._system_proxy_token = None
                restored = True
        self._system_proxy_error = None
        self._current_target = "system"
        self.status_var.set("Disconnected")
        self.proxy_var.set("No active tunnel")
        self.append_log(
            "Tunnel stopped; system proxy settings restored."
            if restored
            else "Tunnel stopped; system proxy restoration will be retried."
        )
        self._refresh_dashboard()

    def _choose_browser(self, browsers: List[Browser]) -> Optional[Browser]:
        """Ask for a browser instead of silently selecting the saved/first one."""

        dialog = tk.Toplevel(self.root)
        dialog.title("Open browser")
        dialog.transient(self.root)
        dialog.resizable(False, False)
        dialog.grab_set()
        frame = ttk.Frame(dialog, padding=16)
        frame.pack(fill="both", expand=True)
        ttk.Label(frame, text="Which browser do you want to open?").pack(anchor="w")
        choice = tk.StringVar(master=dialog, value="")
        combo = ttk.Combobox(
            frame,
            textvariable=choice,
            values=[item.name for item in browsers],
            state="readonly",
        )
        combo.pack(fill="x", pady=12)
        result: Dict[str, Optional[Browser]] = {"browser": None}

        def cancel() -> None:
            dialog.destroy()

        def accept() -> None:
            selected = choice.get()
            if not selected:
                messagebox.showwarning("Arena Proxy", "Choose a browser first.", parent=dialog)
                return
            result["browser"] = next(item for item in browsers if item.name == selected)
            dialog.destroy()

        buttons = ttk.Frame(frame)
        buttons.pack(fill="x")
        ttk.Button(buttons, text="Cancel", command=cancel).pack(side="right", padx=(8, 0))
        ttk.Button(buttons, text="Open", command=accept).pack(side="right")
        dialog.protocol("WM_DELETE_WINDOW", cancel)
        combo.focus_set()
        dialog.wait_window()
        return result["browser"]

    def open_browser(self) -> None:
        if self._closing:
            return
        if self.current is None:
            self._open_after_connect = True
            self.connect_selected(open_after_connect=True)
            return
        if not getattr(self.current, "is_alive", True):
            self.disconnect()
            messagebox.showinfo("Arena Proxy", "The active tunnel stopped. Connect again.", parent=self.root)
            return
        browsers = find_browsers()
        if not browsers:
            messagebox.showerror("Arena Proxy", "No supported browser was found. Install Chrome, Edge, Brave or Firefox.", parent=self.root)
            return
        chosen = self._choose_browser(browsers)
        if chosen is None:
            return
        use_system_proxy = self._current_target != "browser"
        if use_system_proxy and self._system_proxy_token is None:
            try:
                self._system_proxy_token = self.system_proxy.activate(self.current.proxy_url)
                self._system_proxy_error = None
            except Exception as exc:
                self._system_proxy_error = str(exc)
                messagebox.showerror("Arena Proxy", "Could not configure system proxy: %s" % exc, parent=self.root)
                return
        profile = app_data_dir() / ("browser-" + chosen.name.lower().replace(" ", "-"))
        try:
            if use_system_proxy:
                # Preserve the original launch call for system-proxy mode.
                launch_browser(chosen, self.current.proxy_url, self.settings.target_url, profile)
                self.append_log("Opened %s with the active system proxy." % chosen.name)
            else:
                proxy_url = self.current.browser_proxy_url()
                launch_browser(
                    chosen, proxy_url, self.settings.target_url, profile, browser_proxy=True
                )
                self.append_log("Opened %s with the browser-only proxy." % chosen.name)
        except (EngineError, OSError, ValueError) as exc:
            messagebox.showerror("Arena Proxy", str(exc), parent=self.root)

    def on_close(self) -> None:
        if self.busy and not messagebox.askyesno("Arena Proxy", "A background task is running. Close anyway?", parent=self.root):
            return
        self._closing = True
        try:
            self.disconnect()
        except Exception as exc:
            self.append_log("Could not disconnect cleanly: %s" % exc)
        finally:
            try:
                runtime = getattr(self, "_runtime", None)
                if runtime is not None:
                    runtime.close_all()
            except Exception as exc:
                self.append_log("Could not close runtime tunnels during shutdown: %s" % exc)
            try:
                self.system_proxy.close()
            except Exception as exc:
                self.append_log("Could not restore system proxy during shutdown: %s" % exc)
            self.root.destroy()


def settings_test_url(settings: Settings) -> str:
    return settings.test_url


def os_name() -> str:
    import os

    return os.name


def main() -> int:
    if tk is None:
        print("Tkinter is not available in this Python installation.")
        print("On Windows, install Python from python.org with 'tcl/tk' enabled, or use My-Proxy-v8.8.bat.")
        if _TK_ERROR is not None:
            print(_TK_ERROR)
        return 2
    root = tk.Tk()
    ArenaProxyApp(root)
    root.mainloop()
    return 0


if __name__ == "__main__":  # pragma: no cover
    raise SystemExit(main())
