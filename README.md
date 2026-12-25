# Arena Proxy — Python 9.0

`My-Proxy.py` is a modern, dependency-free Python desktop interface for the
proxy manager. The original `My-Proxy-v8.8.bat` is retained as the legacy
Windows version with its advanced location and browser-verification tools.

## Run on Windows

1. Install Python 3 with Tk support (the standard python.org installer includes
   it), then double-click **Run-My-Proxy.bat**, or run:

   ```bat
   py -3 My-Proxy.py
   ```

2. Choose **Add links** and paste a VLESS, VMess, Trojan, Shadowsocks,
   Hysteria2, HTTP or SOCKS5 link. Base64-encoded lists are supported.
3. Select a server, choose **Test selected**, and then **Connect selected**.
   Use **Open browser** to open the target in a browser through the local
   tunnel. The application does not change Windows system proxy settings.

The saved list remains compatible with `Arena-Saved-Proxies.txt` and personal
links can be placed in `Arena-My-Configs.txt` next to the program.

## What the Python version does

- Dark, responsive Tkinter dashboard, server table, settings and activity log.
- Background tests so the interface remains usable during network checks.
- Loopback-only SOCKS5 tunnels for classic HTTP/SOCKS5 proxies.
- Whitelist-based parsing of common Xray share links, including TLS, REALITY,
  ECH, native uTLS fingerprints, FinalMask fragmentation and Hysteria2
  Salamander/Gecko mapping.
- Xray `26.11.9` configuration validation before launch and SHA-256 verified
  Windows downloads on first use. A manually installed Xray path can be set in
  Settings.
- Chromium and Firefox browser launch through a separate profile; no system
  proxy changes.

The Gecko mapping is a compatibility candidate, not a claim of identical
wire-protocol interoperability with native Hysteria2 clients. Public proxies
are not private; do not enter banking details or important passwords through
them.

## Tests

The parser, storage and local tunnel can be tested without a display:

```bash
python -m unittest discover -s tests -v
python -m py_compile My-Proxy.py arena_proxy/*.py
```

The GUI itself requires a desktop Python installation with Tkinter. The legacy
BAT is still available if a Python installation does not include Tk.
