"""Dual-stack (IPv4 + IPv6) zero-cache HTTP server for Tagoloan Rides Flutter Web.

Binds cleanly to BOTH 127.0.0.1 and ::1 on port 8081 and strips ETag/Last-Modified
while sending strict Cache-Control: no-store headers so browsers NEVER serve
stale cached JS or HTML after a rebuild.
"""
import functools
import http.server
import os
import socket
import socketserver
import sys
import threading


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def send_header(self, keyword: str, value: str) -> None:
        if keyword.lower() in ("last-modified", "etag"):
            return
        super().send_header(keyword, value)

    def end_headers(self) -> None:
        self.send_header(
            "Cache-Control",
            "no-store, no-cache, must-revalidate, max-age=0",
        )
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()

    def log_message(self, format: str, *args) -> None:
        pass


class IPv4Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    address_family = socket.AF_INET


class IPv6Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    address_family = socket.AF_INET6

    def server_bind(self) -> None:
        self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
        super().server_bind()


def main() -> None:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8081
    directory = (
        sys.argv[2]
        if len(sys.argv) > 2
        else os.path.join(
            os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
            "build",
            "web_unified",
        )
    )
    handler = functools.partial(NoCacheHandler, directory=directory)

    threads: list[threading.Thread] = []
    v4 = IPv4Server(("127.0.0.1", port), handler)
    threads.append(threading.Thread(target=v4.serve_forever, daemon=True))
    try:
        v6 = IPv6Server(("::1", port), handler)
        threads.append(threading.Thread(target=v6.serve_forever, daemon=True))
    except OSError:
        pass

    for th in threads:
        th.start()
    for th in threads:
        th.join()


if __name__ == "__main__":
    main()
