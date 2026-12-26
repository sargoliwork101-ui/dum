import concurrent.futures
import select
import socket
import socketserver
import struct
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from arena_proxy.classic import ClassicTunnel
from arena_proxy.engine import request_through_proxy
from arena_proxy.http_proxy import HttpProxyBridge
from arena_proxy.models import Server


def _recv_exact(sock, length):
    data = bytearray()
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise EOFError("unexpected EOF")
        data.extend(chunk)
    return bytes(data)


class _TargetHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(204)
        self.end_headers()

    def log_message(self, *_args):
        pass


class _Socks5Handler(socketserver.BaseRequestHandler):
    """A real local SOCKS5 upstream with optional username/password auth."""

    def handle(self):
        upstream = None
        try:
            self.request.settimeout(5)
            version, count = _recv_exact(self.request, 2)
            if version != 5:
                return
            methods = _recv_exact(self.request, count)
            if self.server.require_auth:
                if 2 not in methods:
                    self.request.sendall(b"\x05\xff")
                    return
                self.request.sendall(b"\x05\x02")
                auth_version = _recv_exact(self.request, 1)[0]
                if auth_version != 1:
                    return
                user_len = _recv_exact(self.request, 1)[0]
                username = _recv_exact(self.request, user_len)
                pass_len = _recv_exact(self.request, 1)[0]
                password = _recv_exact(self.request, pass_len)
                self.server.credentials.append((username, password))
                if (username, password) != (b"user", b"pass"):
                    self.request.sendall(b"\x01\x01")
                    return
                self.request.sendall(b"\x01\x00")
            else:
                if 0 not in methods:
                    self.request.sendall(b"\x05\xff")
                    return
                self.request.sendall(b"\x05\x00")
            header = _recv_exact(self.request, 4)
            if header[:2] != b"\x05\x01":
                return
            if header[3] == 1:
                host = socket.inet_ntoa(_recv_exact(self.request, 4))
            elif header[3] == 3:
                length = _recv_exact(self.request, 1)[0]
                host = _recv_exact(self.request, length).decode("idna")
            else:
                return
            port = struct.unpack("!H", _recv_exact(self.request, 2))[0]
            upstream = socket.create_connection((host, port), timeout=5)
            self.request.sendall(b"\x05\x00\x00\x01\x00\x00\x00\x00\x00\x00")
            while True:
                readable, _, _ = select.select([self.request, upstream], [], [], 5)
                if not readable:
                    return
                for source in readable:
                    destination = upstream if source is self.request else self.request
                    data = source.recv(65536)
                    if not data:
                        return
                    destination.sendall(data)
        except (EOFError, OSError, ValueError):
            return
        finally:
            if upstream is not None:
                upstream.close()


class _Socks5Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, address, require_auth=True):
        self.credentials = []
        self.require_auth = require_auth
        super().__init__(address, _Socks5Handler)


class ClassicAsyncTests(unittest.TestCase):
    def setUp(self):
        self.target = ThreadingHTTPServer(("127.0.0.1", 0), _TargetHandler)
        self.proxy = _Socks5Server(("127.0.0.1", 0))
        self.threads = [
            threading.Thread(target=self.target.serve_forever, daemon=True),
            threading.Thread(target=self.proxy.serve_forever, daemon=True),
        ]
        for thread in self.threads:
            thread.start()
        self.server = Server(
            "local-socks",
            "Local SOCKS",
            "socks5",
            "127.0.0.1",
            self.proxy.server_address[1],
            link="socks5://user:pass@127.0.0.1:%d" % self.proxy.server_address[1],
        )

    def tearDown(self):
        self.proxy.shutdown()
        self.target.shutdown()
        self.proxy.server_close()
        self.target.server_close()
        for thread in self.threads:
            thread.join(timeout=3)

    def test_socks5_auth_and_end_to_end_request(self):
        with ClassicTunnel(self.server) as tunnel:
            status, _elapsed, _size = request_through_proxy(
                tunnel.port,
                "http://127.0.0.1:%d/generate_204" % self.target.server_address[1],
                timeout=5,
            )
            self.assertEqual(status, 204)
            self.assertEqual(self.proxy.credentials, [(b"user", b"pass")])
            self.assertGreater(tunnel.traffic.snapshot()["uplink"], 0)
            self.assertGreater(tunnel.traffic.snapshot()["downlink"], 0)

    def test_socks5_no_auth_end_to_end_request(self):
        self.proxy.require_auth = False
        self.server.link = "socks5://127.0.0.1:%d" % self.proxy.server_address[1]
        with ClassicTunnel(self.server) as tunnel:
            status, _elapsed, _size = request_through_proxy(
                tunnel.port,
                "http://127.0.0.1:%d/generate_204" % self.target.server_address[1],
                timeout=5,
            )
            self.assertEqual(status, 204)
            self.assertEqual(self.proxy.credentials, [])

    def test_concurrent_socks5_connections(self):
        with ClassicTunnel(self.server) as tunnel:
            url = "http://127.0.0.1:%d/generate_204" % self.target.server_address[1]

            def request(_index):
                return request_through_proxy(tunnel.port, url, timeout=5)[0]

            with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
                statuses = list(pool.map(request, range(12)))
            self.assertEqual(statuses, [204] * 12)

    def test_http_bridge_close_interrupts_an_active_relay(self):
        with ClassicTunnel(self.server) as tunnel:
            bridge = HttpProxyBridge(tunnel.port)
            bridge.__enter__()
            client = socket.create_connection(("127.0.0.1", bridge.port), timeout=3)
            try:
                authority = "127.0.0.1:%d" % self.target.server_address[1]
                client.sendall(
                    ("CONNECT %s HTTP/1.1\r\nHost: %s\r\n\r\n" % (authority, authority)).encode()
                )
                response = bytearray()
                while b"\r\n\r\n" not in response:
                    response.extend(client.recv(4096))
                self.assertIn(b" 200 ", response.split(b"\r\n", 1)[0])
                bridge.close()
                client.settimeout(3)
                self.assertEqual(client.recv(1), b"")
                self.assertIsNone(bridge._httpd)
                self.assertFalse(bridge._thread.is_alive())
            finally:
                client.close()
                bridge.close()

    def test_close_interrupts_an_active_relay(self):
        tunnel = ClassicTunnel(self.server)
        tunnel.__enter__()
        client = socket.create_connection(("127.0.0.1", tunnel.port), timeout=3)
        try:
            client.sendall(b"\x05\x01\x00")
            self.assertEqual(_recv_exact(client, 2), b"\x05\x00")
            client.sendall(
                b"\x05\x01\x00\x01"
                + socket.inet_aton("127.0.0.1")
                + struct.pack("!H", self.target.server_address[1])
            )
            self.assertEqual(_recv_exact(client, 4), b"\x05\x00\x00\x01")
            _recv_exact(client, 6)
            tunnel.close()
            client.settimeout(3)
            self.assertEqual(client.recv(1), b"")
            self.assertIsNone(tunnel._httpd)
            self.assertFalse(tunnel._thread.is_alive())
        finally:
            client.close()
            tunnel.close()


if __name__ == "__main__":
    unittest.main()
