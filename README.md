# Arena Chrome Proxy

`Arena-Chrome-Proxy.bat` is a Windows helper for opening **arena.ai** in a separate browser profile through a selected public proxy. It also has a limited, direct connectivity check for Arena Breakout: Infinite.

## Use

- Double-click the batch file and choose options **1–4** for its existing arena.ai proxy modes.
- Choose **6** to check HTTPS reachability to the Arena Breakout: Infinite public website and Steam.
- Or run `Arena-Chrome-Proxy.bat /breakout-check` to run that check before browser detection or curl setup.

The game check is **diagnostic only**: it does not connect to game login/match servers, change system routing, configure a VPN, or bypass regional restrictions. An HTTP error may come from a website or region policy.

## Safety notes

- The free proxy list used by the arena.ai modes is untrusted. Do not use those proxies for banking or sensitive accounts; close the browser if it shows a certificate warning.
- The proxy modes affect only the separate browser profile for arena.ai. They are not a game proxy.
- The proxy-search modes need internet access. If curl is missing, the script may download a copy and verify its SHA-256 before extraction.

## Static checks

Run `python -m unittest discover -s Tester -v` to check the batch-file structure and safety guards. These tests do not execute the Windows batch or PowerShell code.
