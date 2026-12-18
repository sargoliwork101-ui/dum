# Arena Chrome Proxy

`Arena-Chrome-Proxy.bat` is a Windows helper for opening **arena.ai** in a separate browser profile through a selected public proxy. It also has a limited, direct connectivity check for Arena Breakout: Infinite.

## Use

- Double-click the batch file and choose options **1–4** for its existing arena.ai proxy modes.
- Choose **6** to check HTTPS reachability to the Arena Breakout: Infinite public website and Steam.
- Or run `Arena-Chrome-Proxy.bat /breakout-check` to run that check before browser detection or curl setup.

The game check is **diagnostic only**: it does not connect to game login/match servers, change system routing, configure a VPN, or bypass regional restrictions. An HTTP error may come from a website or region policy.

## Arena Breakout connection helper

Run `Arena-Connection-Helper.bat` for a separate, free troubleshooting path:

- **Option 1** opens the official Steam listing for the game.
- **Option 2** compares Windows DNS with Cloudflare and Google for the game website (apex and `www`) and Steam.
- **Options 3–4** can set Cloudflare or Google IPv4 DNS on one active physical adapter. They require Administrator rights, ask for confirmation, and save the prior DNS mode/addresses. **Option 5** restores the saved settings.

This may help only when DNS resolution is the problem. It does **not** change your public IP/location, proxy game traffic, test game login/match servers, or bypass regional availability. Public DNS may also be unreachable on some networks.

## Safety notes

- The free proxy list used by the arena.ai modes is untrusted. Do not use those proxies for banking or sensitive accounts; close the browser if it shows a certificate warning.
- The proxy modes affect only the separate browser profile for arena.ai. They are not a game proxy.
- The proxy-search modes need internet access. If curl is missing, the script may download a copy and verify its SHA-256 before extraction.

## Static checks

Run `python -m unittest discover -s Tester -v` to check the batch-file structure and safety guards. These tests do not execute the Windows batch or PowerShell code.
