"""Exercise a real noVNC browser session against a loopback-only, synthetic framebuffer.

Run with an installed wickwatch-browser and a Python environment with Playwright
and Chromium. The test accepts no target address and sends no credentials.
"""
import argparse
from contextlib import closing
import http.client
import os
from pathlib import Path
import re
import selectors
import signal
import socket
from socketserver import BaseRequestHandler, ThreadingTCPServer
import struct
import subprocess
import sys
import tempfile
import threading
from urllib.parse import urlsplit

from playwright.sync_api import sync_playwright


def exact(sock, count):
    value = bytearray()
    while len(value) < count:
        block = sock.recv(count - len(value))
        if not block:
            raise EOFError()
        value.extend(block)
    return bytes(value)


class Framebuffer(BaseRequestHandler):
    def handle(self):
        sock = self.request
        sock.settimeout(15)
        try:
            sock.sendall(b"RFB 003.008\n")
            if exact(sock, 12) != b"RFB 003.008\n":
                return
            # This isolated fake server owns no real desktop, accounts or data.
            sock.sendall(b"\x01\x01")
            assert exact(sock, 1) == b"\x01"
            sock.sendall(struct.pack(">I", 0))
            exact(sock, 1)
            pixel_format = struct.pack(">BBBBHHHBBB3x", 32, 24, 0, 1, 255, 255, 255, 0, 8, 16)
            name = b"Synthetic screen"
            sock.sendall(struct.pack(">HH", 16, 16) + pixel_format + struct.pack(">I", len(name)) + name)
            while True:
                message = exact(sock, 1)[0]
                if message == 0:
                    exact(sock, 19)
                elif message == 2:
                    _, count = struct.unpack(">BH", exact(sock, 3))
                    exact(sock, count * 4)
                elif message == 3:
                    request = exact(sock, 9)
                    if not request[0]:
                        pixels = bytes((29, 169, 83, 0)) * (16 * 16)
                        sock.sendall(struct.pack(">BBHHHHHi", 0, 0, 1, 0, 0, 16, 16, 0) + pixels)
                elif message == 4:
                    pressed, key = struct.unpack(">B2xI", exact(sock, 7))
                    if pressed and key == ord("a"):
                        self.server.key_received.set()
                elif message == 5:
                    mask, _, _ = struct.unpack(">BHH", exact(sock, 5))
                    if mask & 1:
                        self.server.click_received.set()
                else:
                    raise AssertionError(f"unexpected RFB message {message}")
        except (EOFError, ConnectionError):
            pass


def viewer_url(process):
    with selectors.DefaultSelector() as ready:
        ready.register(process.stdout, selectors.EVENT_READ)
        if not ready.select(timeout=15):
            raise RuntimeError("bridge did not start")
        line = process.stdout.readline()
        if not re.fullmatch(r"Open http://127\.0\.0\.1:\d+/vnc\.html\n", line):
            raise RuntimeError(f"unexpected bridge output: {line!r}")
        return line.split()[1]


def response(url, path, headers):
    info = urlsplit(url)
    with closing(http.client.HTTPConnection(info.hostname, info.port, timeout=4)) as conn:
        conn.request("GET", path, headers=headers)
        return conn.getresponse().status


def exercise_viewer(page, url, fixture):
    page.goto(url)
    page.get_by_role("button", name="Connect").click(timeout=10000)
    page.wait_for_selector("html.noVNC_connected", timeout=10000)
    canvas = page.locator("#noVNC_container canvas")
    page.wait_for_function("""() => {
        const c = document.querySelector('#noVNC_container canvas');
        if (!c || c.width !== 16 || c.height !== 16) return false;
        return c.getContext('2d').getImageData(8,8,1,1).data[1] === 169;
    }""", timeout=10000)
    canvas.click()
    page.keyboard.press("a")
    assert fixture.key_received.wait(3) and fixture.click_received.wait(3)


def verify_launcher_shutdown(install_script):
    # --connect uses the standard Screen Sharing port. Bind an owned loopback
    # fixture first, failing if that port is in use, before launching anything.
    with socket.socket() as target, tempfile.TemporaryDirectory(prefix="wickwatch-launch-test-") as tempdir:
        target.bind(("127.0.0.1", 5900))
        target.listen()
        destination = Path(tempdir) / "companion"
        for first_install in (True, False):
            env = {**os.environ, "BROWSER": "true"}
            process = subprocess.Popen([sys.executable, install_script, "--destination", destination,
                                        "--connect", "127.0.0.1"],
                                       stdout=subprocess.PIPE, text=True, env=env, start_new_session=True)
            try:
                # Fresh installation also reports pip and installation progress.
                while True:
                    line = process.stdout.readline()
                    if not line:
                        raise RuntimeError(f"launcher exited without starting the bridge ({process.poll()})")
                    if line.startswith("Open http://"):
                        url = line.split()[1]
                        break
                info = urlsplit(url)
                with socket.create_connection((info.hostname, info.port), timeout=5) as handler:
                    handler.sendall(b"GET /vnc.html HTTP/1.1\r\n")  # keep this request outstanding
                    process.terminate()
                    assert process.wait(timeout=5) == -signal.SIGTERM
                    try:
                        assert handler.recv(1) == b""
                    except ConnectionResetError:
                        pass
                with socket.socket() as probe:
                    assert probe.connect_ex((info.hostname, info.port)) != 0
                print("SIGTERM closed the listener and active handler after", "first install" if first_install else "reuse")
            finally:
                try:
                    os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                process.wait(timeout=5)
                process.stdout.close()


def verify(browser, program):
    with ThreadingTCPServer(("127.0.0.1", 0), Framebuffer) as fixture:
        fixture.daemon_threads = True
        fixture.key_received = threading.Event()
        fixture.click_received = threading.Event()
        threading.Thread(target=fixture.serve_forever, daemon=True).start()
        process = subprocess.Popen([program, "127.0.0.1", "--port", str(fixture.server_address[1]), "--no-open"],
                                   stdout=subprocess.PIPE, text=True)
        try:
            url = viewer_url(process)
            info = urlsplit(url)
            assert response(url, "/vnc.html", {"Host": "example.invalid"}) == 403
            assert response(url, "/websockify", {"Origin": "https://example.invalid", "Upgrade": "websocket"}) == 403
            assert response(url, "/websockify?target=test", {"Origin": f"http://{info.netloc}", "Upgrade": "websocket"}) == 403
            assert response(url, "/app/", {}) == 404
            page = browser.new_page()
            try:
                exercise_viewer(page, url, fixture)
                print("Viewer connected, displayed fixture pixels, delivered mouse and key events; local origin checks passed.")
            finally:
                page.close()
        finally:
            process.send_signal(signal.SIGINT)
            process.wait(timeout=5)
            process.stdout.close()
            fixture.shutdown()
        assert process.returncode == 0
        with socket.socket() as probe:
            assert probe.connect_ex((info.hostname, info.port)) != 0
    # This port belonged only to our fixture and has now been closed.
    failed = subprocess.run([program, "127.0.0.1", "--port", str(fixture.server_address[1]), "--no-open"],
                            capture_output=True, text=True, timeout=10)
    assert failed.returncode == 1 and "Cannot reach Screen Sharing" in failed.stderr


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("program", type=Path)
    parser.add_argument("--check-installer", type=Path,
                        help="also test fresh/reused --connect termination, requires downloads and free loopback port 5900")
    parser.add_argument("--chromium", help="already-installed Chromium executable")
    args = parser.parse_args()
    if args.check_installer:
        verify_launcher_shutdown(args.check_installer.resolve())
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=args.chromium)
        try:
            verify(browser, str(args.program.resolve()))
        finally:
            browser.close()
