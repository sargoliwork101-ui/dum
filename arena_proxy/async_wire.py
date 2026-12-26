"""Bounded asyncio helpers for the SOCKS5 and HTTP proxy wire protocols."""

from __future__ import annotations

import asyncio
import socket

from .net import EngineError


WIRE_TIMEOUT = 15.0


async def read_exact(reader: asyncio.StreamReader, length: int) -> bytes:
    try:
        return await asyncio.wait_for(reader.readexactly(length), timeout=WIRE_TIMEOUT)
    except asyncio.IncompleteReadError as exc:
        raise EngineError("The proxy closed the connection") from exc


async def read_until(
    reader: asyncio.StreamReader,
    marker: bytes,
    limit: int = 65536,
) -> bytes:
    data = bytearray()
    loop = asyncio.get_running_loop()
    deadline = loop.time() + WIRE_TIMEOUT
    while marker not in data:
        remaining = deadline - loop.time()
        if remaining <= 0:
            raise asyncio.TimeoutError("Proxy response timed out")
        chunk = await asyncio.wait_for(reader.read(4096), timeout=remaining)
        if not chunk:
            raise EngineError("The proxy closed the connection")
        data.extend(chunk)
        if len(data) > limit:
            raise EngineError("Proxy response headers are too large")
    return bytes(data)


async def read_address(reader: asyncio.StreamReader, atyp: int) -> str:
    if atyp == 1:
        return socket.inet_ntoa(await read_exact(reader, 4))
    if atyp == 4:
        return socket.inet_ntop(socket.AF_INET6, await read_exact(reader, 16))
    if atyp == 3:
        length = (await read_exact(reader, 1))[0]
        try:
            return (await read_exact(reader, length)).decode("idna")
        except UnicodeError as exc:
            raise EngineError("Invalid domain name in SOCKS request") from exc
    raise EngineError("Unsupported SOCKS address type")


async def send_socks_reply(writer: asyncio.StreamWriter, code: int) -> None:
    writer.write(b"\x05" + bytes([code]) + b"\x00\x01\x00\x00\x00\x00\x00\x00")
    await writer.drain()


async def read_socks_reply(reader: asyncio.StreamReader) -> None:
    header = await read_exact(reader, 4)
    if header[0] != 5 or header[1] != 0:
        raise EngineError("The upstream SOCKS5 proxy rejected the connection")
    await read_address(reader, header[3])
    await read_exact(reader, 2)
