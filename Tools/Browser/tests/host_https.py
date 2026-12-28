"""Check a private HTTPS browser connection using only disposable loopback fixtures (Linux).

Requires Python Playwright, Chromium, nginx, OpenSSL and NSS certutil. All trust
material and user data live in this test's temporary directory.
"""
import argparse
from contextlib import contextmanager
import http.client
import os
from pathlib import Path
import socket
import ssl
import subprocess
import tempfile
import threading
import time

from playwright.sync_api import sync_playwright

from smoke import Framebuffer, ThreadingTCPServer, exercise_viewer


def run(*args):
    subprocess.run(args, check=True, capture_output=True)


def make_certificates(work, home, certutil):
    ca_config = work / "ca.cnf"
    ca_config.write_text("[req]\nprompt=no\ndistinguished_name=subject\nx509_extensions=ca\n"
                         "[subject]\nCN=Wickwatch temporary test CA\n[ca]\n"
                         "basicConstraints=critical,CA:TRUE,pathlen:0\n"
                         "keyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n")
    run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-config", ca_config,
        "-keyout", work / "ca.key", "-out", work / "ca.pem")
    run("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-subj", "/CN=viewer.localhost",
        "-keyout", work / "server.key", "-out", work / "server.csr")
    (work / "server.ext").write_text("basicConstraints=critical,CA:FALSE\nextendedKeyUsage=serverAuth\n"
                                     "subjectAltName=DNS:viewer.localhost\nkeyUsage=critical,digitalSignature,keyEncipherment\n"
                                     "subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid:always\n")
    run("openssl", "x509", "-req", "-in", work / "server.csr", "-days", "1",
        "-CA", work / "ca.pem", "-CAkey", work / "ca.key", "-CAcreateserial",
        "-extfile", work / "server.ext", "-out", work / "server.pem")
    nss = home / ".pki/nssdb"
    nss.mkdir(parents=True)
    run(certutil, "-N", "-d", "sql:" + str(nss), "--empty-password")
    run(certutil, "-A", "-d", "sql:" + str(nss), "-n", "Fixture CA", "-t", "C,,", "-i", work / "ca.pem")


def available_ports():
    with socket.socket() as bridge, socket.socket() as proxy:
        bridge.bind(("127.0.0.1", 0))
        proxy.bind(("127.0.0.1", 0))
        return bridge.getsockname()[1], proxy.getsockname()[1]


@contextmanager
def running(command):
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try:
        yield process
    finally:
        process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        process.stdout.close()
        process.stderr.close()


def wait_listening(port, process):
    deadline = time.monotonic() + 8
    while True:
        if process.poll() is not None:
            raise RuntimeError(f"fixture exited: {process.stderr.read()}")
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.3):
                return
        except OSError:
            if time.monotonic() >= deadline:
                raise RuntimeError("fixture did not start")
            time.sleep(0.05)


def tls_response(port, authority, path, context, origin=None):
    # Create a fresh trust context for this fixture, with hostname verification.
    with socket.create_connection(("127.0.0.1", port), timeout=4) as raw:
        with context.wrap_socket(raw, server_hostname="viewer.localhost") as sock:
            headers = ["GET " + path + " HTTP/1.1", "Host: " + authority, "Connection: close"]
            if origin is not None:
                headers += ["Upgrade: websocket", "Origin: " + origin, "Sec-WebSocket-Version: 13"]
            sock.sendall(("\r\n".join(headers) + "\r\n\r\n").encode("ascii"))
            response = http.client.HTTPResponse(sock)
            response.begin()
            return response.status, response.headers


def verify(work, args):
    home = work / "home"
    make_certificates(work, home, args.certutil)
    with ThreadingTCPServer(("127.0.0.1", 0), Framebuffer) as fixture:
        fixture.daemon_threads = True
        fixture.key_received = threading.Event()
        fixture.click_received = threading.Event()
        threading.Thread(target=fixture.serve_forever, daemon=True).start()
        try:
            listener, port = available_ports()
            authority = f"viewer.localhost:{port}"
            origin = "https://" + authority
            with running([args.program, "--host-origin", origin, "--listen-port", str(listener),
                          "--port", str(fixture.server_address[1])]) as bridge:
                wait_listening(listener, bridge)
                config = work / "nginx.conf"
                config.write_text(f"""
daemon off;
error_log "{work}/nginx.log";
pid "{work}/nginx.pid";
events {{}}
http {{
  access_log off;
  client_body_temp_path "{work}/client";
  proxy_temp_path "{work}/proxy";
  fastcgi_temp_path "{work}/fastcgi";
  uwsgi_temp_path "{work}/uwsgi";
  scgi_temp_path "{work}/scgi";
  server {{
    listen 127.0.0.1:{port} ssl;
    server_name viewer.localhost;
    ssl_certificate "{work}/server.pem";
    ssl_certificate_key "{work}/server.key";
    location / {{
      proxy_pass http://127.0.0.1:{listener};
      proxy_http_version 1.1;
      proxy_set_header Host $http_host;
      proxy_set_header Upgrade $http_upgrade;
      proxy_set_header Connection upgrade;
    }}
  }}
}}
""")
                with running([args.nginx, "-p", str(work), "-c", str(config)]) as proxy:
                    wait_listening(port, proxy)
                    trust = ssl.create_default_context(cafile=str(work / "ca.pem"))
                    status, headers = tls_response(port, authority, "/vnc.html", trust)
                    assert status == 200 and "wss://" + authority in headers["Content-Security-Policy"]
                    assert tls_response(port, "wrong.localhost", "/vnc.html", trust)[0] == 403
                    for rejected in ["https://other.localhost", "http://" + authority, "https://viewer.localhost"]:
                        assert tls_response(port, authority, "/websockify", trust, rejected)[0] == 403
                    with sync_playwright() as playwright:
                        context = playwright.chromium.launch_persistent_context(
                            work / "profile", executable_path=args.chromium, env={**os.environ, "HOME": str(home)},
                            args=["--host-resolver-rules=MAP viewer.localhost 127.0.0.1"], headless=True)
                        try:
                            page = context.new_page()
                            sockets = []
                            page.on("websocket", lambda ws: sockets.append(ws.url))
                            exercise_viewer(page, origin + "/vnc.html", fixture)
                            assert sockets == [f"wss://{authority}/websockify"]
                        finally:
                            context.close()
        finally:
            fixture.shutdown()
    print("Trusted HTTPS/WSS, fake pixels, mouse/key delivery, Host and Origin rejection: OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("program", type=Path)
    parser.add_argument("--chromium")
    parser.add_argument("--nginx", default="nginx")
    parser.add_argument("--certutil", default="certutil")
    args = parser.parse_args()
    args.program = args.program.resolve()
    for origin in ["http://viewer.localhost", "https://viewer.localhost/path", "https://name@viewer.localhost",
                   "https://viewer.localhost?x=1", "https://viewer.localhost:0", "https://viewer.localhost:65536"]:
        assert subprocess.run([args.program, "--host-origin", origin], capture_output=True, timeout=5).returncode == 2
    assert subprocess.run([args.program, "--host-origin", "https://viewer.localhost", "another.localhost"],
                          capture_output=True, timeout=5).returncode == 2
    with tempfile.TemporaryDirectory(prefix="wickwatch-host-test-") as directory:
        verify(Path(directory), args)
