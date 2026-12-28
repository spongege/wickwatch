"""Use a local browser or serve this Mac through an existing private HTTPS endpoint."""
import argparse
import logging
import re
from pathlib import Path
import socket
from urllib.parse import urlsplit
import webbrowser

from websockify.websocketproxy import LibProxyServer, ProxyRequestHandler


class LoopbackHandler(ProxyRequestHandler):
    def parse_request(self):
        if not super().parse_request():
            return False
        if self.headers.get_all("Host") != [self.server.authority]:
            self.send_error(403)
            return False
        return True

    def handle_upgrade(self):
        if self.path != "/websockify" or self.headers.get_all("Origin") != [self.server.origin]:
            self.send_error(403)
            return
        super().handle_upgrade()

    def end_headers(self):
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy",
                         f"frame-ancestors 'none'; base-uri 'none'; object-src 'none'; "
                         f"connect-src 'self' {self.server.websocket_origin}")
        super().end_headers()


class Controller(LibProxyServer):
    daemon_threads = True
    unix_listen = False
    file_only = True

    def __init__(self, host, port, listen_port, viewer, host_origin=None):
        super().__init__(RequestHandlerClass=LoopbackHandler, listen_host="127.0.0.1", listen_port=listen_port,
                         target_host=host, target_port=port, web=str(viewer))
        self.loopback_url = f"http://127.0.0.1:{self.server_port}"
        self.origin = host_origin or self.loopback_url
        self.authority = urlsplit(self.origin).netloc
        self.websocket_origin = ("wss://" if host_origin else "ws://") + self.authority


def https_origin(text):
    # Accept one DNS name and optional port. Never infer the allowed endpoint from proxy headers.
    match = re.fullmatch(r"https://([a-zA-Z0-9.-]+)(?::([0-9]{1,5}))?/?", text)
    if match:
        hostname, raw_port = match.groups()
        labels = hostname.split(".")
        port = int(raw_port or "443")
        if (1 < len(labels) and len(hostname) <= 253 and not labels[-1].isdigit()
                and all(re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", label) for label in labels)
                and 1 <= port <= 65535):
            return "https://" + hostname.lower() + ("" if port == 443 else f":{port}")
    raise argparse.ArgumentTypeError("use one HTTPS origin with a DNS hostname and optional port, without a path")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", nargs="?", help="Mac hostname or IPv4/IPv6 address, without vnc:// or credentials")
    parser.add_argument("--host-origin", type=https_origin, metavar="HTTPS_ORIGIN",
                        help="on the Mac, serve only its own Screen Sharing through this private HTTPS origin")
    parser.add_argument("--port", type=int, default=5900, help="Screen Sharing port on the Mac")
    parser.add_argument("--listen-port", type=int, default=0, help="local port; default chooses an available port")
    parser.add_argument("--no-open", action="store_true", help="print the local URL without opening a browser")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or not 0 <= args.listen_port <= 65535:
        parser.error("invalid TCP port")
    if bool(args.host) == bool(args.host_origin):
        parser.error("choose a remote Mac hostname (controller mode) OR --host-origin (host mode)")
    host = args.host or "127.0.0.1"
    if host.startswith("[") and host.endswith("]"):
        host = host[1:-1]
    if (not host or host.startswith("-") or any(c.isspace() or c in "/@?#" for c in host)):
        parser.error("use only the Mac's hostname or address")
    try:
        # Check the exact target before launching a UI. Screen Sharing gets a new
        # connection after Connect. Keep the preflight address stable for this run.
        with socket.create_connection((host, args.port), timeout=4) as probe:
            address = probe.getpeername()[0]
            if probe.family == socket.AF_INET6 and probe.getpeername()[3]:
                address += "%" + str(probe.getpeername()[3])
    except OSError as error:
        parser.exit(1, f"Cannot reach Screen Sharing on {host} port {args.port}: {error}\n"
                       "Check the Mac’s Sharing settings and the controller's LAN/VPN route.\n")
    viewer = Path(__file__).resolve().parent / "viewer"
    if not (viewer / "vnc.html").is_file():
        parser.exit(1, "Viewer assets missing. Run Tools/Browser/install.py first.\n")
    logging.basicConfig(level=logging.WARNING)
    try:
        with Controller(address, args.port, args.listen_port, viewer, args.host_origin) as server:
            url = server.origin + "/vnc.html"
            print(f"Open {url}\nScreen Sharing target: {host} port {args.port}\nPress Ctrl-C to stop.", flush=True)
            if args.host_origin:
                print(f"Private HTTPS reverse proxy: preserve Host and Origin, and forward / to {server.loopback_url}",
                      flush=True)
                if urlsplit(args.host_origin).hostname.endswith(".ts.net"):
                    port = urlsplit(args.host_origin).port or 443
                    print(f"On this Mac, run in another terminal: tailscale serve --https={port} {server.loopback_url}",
                          flush=True)
            elif not args.no_open:
                webbrowser.open(url)
            try:
                # A foreground process exits on signals; it does not need the
                # 500 ms shutdown polling used by socketserver.serve_forever().
                while True:
                    server.handle_request()
            except KeyboardInterrupt:
                pass
    except OSError as error:
        parser.exit(1, f"Could not start the loopback bridge: {error}\n")


if __name__ == "__main__":
    main()
