"""Low-level socket and SOCKS5 primitives used by the tunnel engines.

Keeping wire-format code here makes the higher-level proxy managers small and
also gives the relay the same bounded-header and timeout behavior everywhere.
"""

from __future__ import annotations

import select
import socket
import struct
import time
from typing import Callable, Optional


class EngineError(RuntimeError):
    pass


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return int(sock.getsockname()[1])


def _recv_exact(sock: socket.socket, length: int) -> bytes:
    data = bytearray()
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
    return bytes(data)


def _recv_until(
    sock: socket.socket,
    marker: bytes,
    limit: int = 65536,
    deadline: Optional[float] = None,
) -> bytes:
    """Read bounded headers, optionally stopping at an absolute deadline."""

    data = bytearray()
    while marker not in data:
        if deadline is not None:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise socket.timeout("Proxy response timed out")
            sock.settimeout(remaining)
        chunk = sock.recv(4096)
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
        if len(data) > limit:
            raise EngineError("Proxy response headers are too large")
    return bytes(data)


def _encode_address(host: str) -> bytes:
    host = host.strip("[]")
    try:
        address = __import__("ipaddress").ip_address(host)
    except ValueError:
        encoded = host.encode("idna")
        if not 1 <= len(encoded) <= 255:
            raise EngineError("Invalid destination host")
        return b"\x03" + bytes([len(encoded)]) + encoded
    if address.version == 4:
        return b"\x01" + address.packed
    return b"\x04" + address.packed


def _read_socks_address(sock: socket.socket, atyp: int) -> str:
    if atyp == 1:
        return socket.inet_ntoa(_recv_exact(sock, 4))
    if atyp == 4:
        return socket.inet_ntop(socket.AF_INET6, _recv_exact(sock, 16))
    if atyp == 3:
        length = _recv_exact(sock, 1)[0]
        try:
            # Python's IDNA codec does not support the ``replace`` error
            # handler.  Valid SOCKS domain names must be decoded strictly;
            # malformed wire data becomes a normal engine error instead of
            # aborting the local tunnel before any upstream request is sent.
            return _recv_exact(sock, length).decode("idna")
        except UnicodeError as exc:
            raise EngineError("Invalid domain name in SOCKS request") from exc
    raise EngineError("Unsupported SOCKS address type")


def _read_socks_reply(sock: socket.socket) -> None:
    header = _recv_exact(sock, 4)
    if header[0] != 5 or header[1] != 0:
        raise EngineError("The upstream SOCKS5 proxy rejected the connection")
    _read_socks_address(sock, header[3])
    _recv_exact(sock, 2)


def _relay(
    client: socket.socket,
    upstream: socket.socket,
    on_bytes: Optional[Callable[[int, int], None]] = None,
) -> None:
    client.settimeout(1)
    upstream.settimeout(1)
    while True:
        readable, _, _ = select.select([client, upstream], [], [], 1)
        if not readable:
            continue
        for source in readable:
            destination = upstream if source is client else client
            try:
                data = source.recv(65536)
            except (OSError, socket.timeout):
                continue
            if not data:
                return
            destination.sendall(data)
            if on_bytes is not None:
                # Count only bytes successfully written to the destination.
                # Monitoring must never be allowed to break the relay.
                try:
                    if source is client:
                        on_bytes(len(data), 0)
                    else:
                        on_bytes(0, len(data))
                except Exception:
                    pass
