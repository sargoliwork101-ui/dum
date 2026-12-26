# Arena Proxy — Python 9.0

`My-Proxy.py` now starts a dark, Persian (RTL), responsive web interface with
a Python backend. The earlier Tkinter interface is still available as
`python -m arena_proxy.gui`, and `My-Proxy-v8.8.bat` remains the legacy Windows
version with its advanced location and browser-verification tools.

## Run on Windows

1. Install Python 3 (the standard python.org installer is sufficient for the
   web interface), then double-click **Run-My-Proxy.bat**, or run:

   ```bat
   py -3 My-Proxy.py
   ```

2. The program prints a local address and opens it in your browser. Keep the
   Python console open while using the proxy.
3. Use **جستجوی خودکار سرورها** to find supported public lists, or **افزودن سرور**
   to paste one link per line / **ایمپورت از URL** for a list. Select a server,
   press **تست**, and then **اتصال**. In the destination dialog choose **فقط
   مرورگر** (browser only, without changing Windows/GNOME proxy settings),
   **ویندوز / سیستم** (system proxy), or **مرورگر و ویندوز / سیستم** (both).
   Browser and both require you to choose the browser before anything opens;
   the same prompt is required when auto-connect or an explicit request opens
   a browser in system mode.
   Automatic discovery can be disabled in Settings; it runs in the background
   and does not block the interface.

The interface has three clear steps: choose a server, test it, and connect.
All interface assets, including the Vazirmatn font, are served locally; the page
itself does not need a CDN or internet connection. Public-list discovery,
first-time Xray download, and external test/target pages may need internet
access. Closing the last browser tab restores the previous system proxy
settings immediately, then stops the active proxy tunnel (and any pending
connection) and shuts down the local application server after a short reload
grace period; there is no separate shutdown click. The `pagehide` notification
is sent for BFCache as well, so a window close does not wait for the long
heartbeat timeout. Closing one tab while another Arena Proxy tab remains open
leaves the app running for that tab. A replacement page or BFCache restore can
resume the retained tunnel during the grace period. A non-graceful close stops
the server immediately. `--no-browser-lifecycle` is the explicit exception for
API-only/long-running previews: it keeps the HTTP server alive after the last
page closes. A full application shutdown also closes active, testing, and
still-starting tunnels and their local proxy bridges, then restores the previous
Windows/GNOME proxy settings. Saved servers, settings, and logs are not deleted.

Browser close notifications are only a fast path. Each page also sends a
heartbeat, and the Python server expires silent sessions and performs the same
tunnel/server shutdown if a tab crashes or the close request is lost. The
fallback timeout is intentionally longer than a normal heartbeat interval so a
background tab is not treated as closed merely because its timers are throttled.
For an API-only or long-running preview, use `--no-browser-lifecycle` to keep
the HTTP server alive after the last page closes.

## What the Python version does

- Dark, responsive Persian (RTL) interface with large buttons, server
  search/filter, connection status, dashboard metrics, settings and an activity log.
  The header switch offers **ساده** (connection, server selection, adding links and
  individual tests) and **پیشرفته** (all tools, including automatic discovery,
  URL import, advanced settings and activity logs). The choice is saved in
  `settings.json` and defaults to simple mode.
- Vazirmatn 33.0.3 Regular/Medium/SemiBold/Bold WOFF2 files are bundled in
  `arena_proxy/static/fonts` with their OFL license and authors notice.
- In the web interface, automatic background discovery restores the fresh-list
  search from the BAT:
  Xray/share-link lists and classic HTTP/SOCKS lists are downloaded in parallel,
  deduplicated and validated. Raw GitHub lists automatically fall back to
  jsDelivr mirrors, and ProxyScrape API endpoints provide a non-GitHub path.
  Unsupported protocols and private addresses are skipped; discovery does not
  prove that a server works, so use **تست همه**.
- Add links by pasting them or choosing a local text/base64 file; import a list
  from an HTTP(S) URL. Refresh reloads saved lists and settings from disk.
- Background tests and Xray jobs with a global progress panel: discovery,
  test-all and single-server tests show real percentages/counts; server tests
  also identify the active server and its current stage, including how many
  tests remain. Connect and import show an animated working state. Errors still
  produce a visible notification.
- Connectivity tests try the primary test URL and then configurable fallback
  URLs (Settings → fallback test URLs) when a domain is blocked or returns an
  unsuccessful response. Each attempt and the complete fallback sequence have
  bounded deadlines, so a slow network cannot hang a scan.
- List imports, automatic discovery and the first Xray download share a bounded
  HTTP helper with transient retries, size limits and atomic partial-file
  cleanup. A failed download never replaces a verified archive.
- The **ترافیک** page shows live uplink/downlink byte counters and rates, plus
  a per-connection bar chart for recent sent/received volumes. Classic tunnels
  record recent destination metadata per connection; Xray
  exposes cumulative inbound counters through its loopback-only `/debug/vars`
  metrics listener. Only destinations, timestamps, states and byte counts are
  retained—packet payloads, HTTP bodies, cookies and credentials are not logged.
- Save/download the activity log, open the saved-data folder, and validate an
  Xray executable path from Settings. Connection and test stages, HTTP statuses,
  local tunnel ports and sanitized upstream errors are included so a failed
  connection can be diagnosed without logging share links or credentials. The
  browser file picker is used for text lists; executable paths are entered
  manually because browsers cannot read an arbitrary local file path.
- Loopback-only asynchronous SOCKS5 tunnels for classic HTTP/SOCKS5 proxies,
  with bounded handshakes, backpressure and interruption of active relays on
  shutdown.
- Whitelist-based parsing of common Xray share links, including TLS, REALITY,
  ECH, native uTLS fingerprints, FinalMask fragmentation and Hysteria2
  Salamander/Gecko mapping.
- Xray `26.12.22` configuration validation before launch and SHA-256 verified
  Windows downloads on first use. A manually installed Xray path can be set in
  Settings.
- Active connections manage the per-user system proxy through a loopback HTTP
  bridge when a backend is available. The web interface asks for an explicit
  destination: browser-only mode uses a private loopback HTTP CONNECT bridge
  and leaves Windows/GNOME settings untouched; system/both modes use the
  per-user system proxy. Chromium and Firefox open a clean profile with
  extensions disabled, and the browser picker is required before a new
  browser-opening flow. Disconnecting or closing the app restores settings
  that were changed. Connectivity tests do not change the system proxy.
  Windows and GNOME Linux backends are supported. On an unsupported system
  the local tunnel remains available with an explicit warning, and the browser
  is not opened directly in system/both mode. The Tkinter dashboard also offers
  the browser/system/both destination selector and asks for a browser before
  opening one.
- Working servers are automatically listed first in ascending ping order after
  every test result; failed and untested rows stay after them. The server list
  also has a **Sort by ping** action. Untested rows have no numeric ping and are
  never treated as zero-millisecond working servers.
- Compatible saved-list files: `Arena-Saved-Proxies.txt` and personal links in
  `Arena-My-Configs.txt` next to the program.

The Gecko mapping is a compatibility candidate, not a claim of identical
wire-protocol interoperability with native Hysteria2 clients. Public proxies
are not private; do not enter banking details or important passwords through
them.

## Module map

The connection engine is split by responsibility rather than by UI:

- `net.py`: bounded socket/SOCKS wire primitives and the relay.
- `classic.py`: asynchronous HTTP/SOCKS5 classic tunnels and relay lifecycle.
- `xray.py`: verified Xray installation, validation and process lifecycle.
- `http_proxy.py`: loopback HTTP CONNECT bridges for the OS proxy backend and
  browser-only mode.
- `browser.py`: browser discovery, browser selection support and clean-profile
  launching with either system or explicit proxy settings.
- `http_client.py`: shared bounded/retrying downloads.
- `engine.py`: the stable public connection API used by both front ends.
- `web_http.py`: HTTP routes and local static assets; `web.py` owns application
  state and background jobs.

## Tests and local preview

The parser, storage, tunnel and HTTP API can be tested without a desktop:

```bash
python -m unittest discover -s tests -v
python -m py_compile My-Proxy.py arena_proxy/*.py
```

For a remote preview, start the same server on all interfaces (the API remains
same-origin and uses relative URLs):

```bash
python3 -m arena_proxy.web --host 0.0.0.0 --port 0 --no-browser --no-discover
```

`--no-discover` is useful for an offline preview or tests. Omit it when you want
the normal startup discovery (also controlled by **جستجوی خودکار سرورها هنگام
شروع** in Settings). Add `--no-browser-lifecycle` only when you intentionally
want a persistent preview/API server instead of the normal close-the-last-tab
shutdown behavior.

The legacy BAT is still available if you need its advanced Windows location or
browser-verification features.
