"""Check real agent acquisition and grace expiry with the Wickwatch controls closed."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import platform
import selectors
import subprocess
import tempfile
import time

from desktop import build_probe, holds, launch


def wait_for_panel_close(app):
    with selectors.DefaultSelector() as events:
        events.register(app.stdout, selectors.EVENT_READ)
        if not events.select(timeout=30):
            raise RuntimeError("Wickwatch did not finish opening and closing its controls")
        line = app.stdout.readline()
        if line != b"Controls closed\n":
            raise RuntimeError(f"unexpected UI check output: {line!r}")


def check_alive(app):
    status = app.poll()
    if status is not None:
        raise RuntimeError(f"Wickwatch exited while monitoring in the background ({status})")


def check_scenario(executable, fixture, mode):
    # Each packaged app instance watches only its unique fixture name. A user's real
    # coding agents and the other mode's fixture cannot extend this assertion.
    domain = None
    try:
        with launch(executable, "--agent-check", mode, fixture.name, stdout=subprocess.PIPE) as app:
            domain = "Wickwatch.check." + str(app.pid)
            with app.stdout:
                wait_for_panel_close(app)
                if holds(app.pid):
                    raise RuntimeError(f"{mode}: unexpected assertion before fixture startup")
                with launch(fixture, mode) as target:
                    limit = time.monotonic() + 20
                    while not holds(app.pid):
                        check_alive(app)
                        if target.poll() is not None or time.monotonic() >= limit:
                            raise RuntimeError(f"{mode}: fixture did not acquire the real assertion")
                        time.sleep(0.2)
                stopped = time.monotonic()
                while holds(app.pid):
                    check_alive(app)
                    elapsed = time.monotonic() - stopped
                    if elapsed > 100:
                        raise RuntimeError(f"{mode}: assertion persisted past the grace period")
                    time.sleep(1)
                check_alive(app)
                elapsed = time.monotonic() - stopped
                # The fixture is terminated as soon as its first assertion appears.
                # Allow one scan interval and polling jitter around the 90s deadline.
                if not 85 <= elapsed <= 101:
                    raise RuntimeError(f"{mode}: unexpected time to release ({elapsed:.1f}s)")
                print(f"{mode}: hidden panel, real fixture acquired, assertion released "
                      f"{elapsed:.1f}s after fixture exit; app still running", flush=True)
    finally:
        if domain:
            subprocess.run(["/usr/bin/defaults", "delete", domain], check=False,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("run on a logged-in macOS desktop")
    executable = args.app.resolve() / "Contents/MacOS/Wickwatch"
    with tempfile.TemporaryDirectory(prefix="wickwatch-agent-") as folder:
        with ThreadPoolExecutor(max_workers=2) as workers:
            futures = [workers.submit(check_scenario, executable, build_probe(Path(folder)), mode)
                       for mode in ("presence", "activity")]
            for future in futures:
                future.result()


if __name__ == "__main__":
    main()
