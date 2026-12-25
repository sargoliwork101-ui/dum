#!/usr/bin/env python3
"""Start the modern Arena Proxy Python application.

The default interface is a small local web app; the earlier Tkinter front end
remains available as ``python -m arena_proxy.gui`` for desktop-only setups.
"""

from arena_proxy.web import main


if __name__ == "__main__":
    raise SystemExit(main())
