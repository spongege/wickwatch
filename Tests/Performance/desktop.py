"""Sample a real, isolated Wickwatch.app on a logged-in macOS desktop."""
import argparse
import contextlib
import json
from pathlib import Path
import platform
import plistlib
import statistics
import subprocess
import tempfile
import time
import uuid


@contextlib.contextmanager
def launch(*args, **options):
    process = subprocess.Popen(args, **options)
    try:
        yield process
    finally:
        if process.poll() is None:
            process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()


def holds(pid):
    rows = subprocess.check_output(["/usr/bin/pmset", "-g", "assertions"], text=True)
    return any(f"pid {pid}(" in row and "Wickwatch session" in row for row in rows.splitlines())


def build_probe(folder):
    probe = folder / ("ww" + uuid.uuid4().hex[:10])
    subprocess.run(["/usr/bin/xcrun", "clang", "-O2", "-Wall", "-Werror",
                    Path(__file__).with_name("probe.c"), "-o", probe], check=True)
    return probe


def sample(probe, pid):
    fields = subprocess.check_output([probe, str(pid)], text=True).split()
    return [float(field) for field in fields]


def measure(app, probe, duration, scenario, domain, theme):
    mode = "off" if scenario == "idle" else scenario
    # Using a fresh bundle ID also isolates UserDefaults and the saved window state
    # from any installed copy. No preference is written to the real app's domain.
    prefs = {"mode": mode, "extra": probe.name, "companion": True, "protect": False,
             "interfaceTheme": theme}
    subprocess.run(["/usr/bin/defaults", "import", domain, "-"],
                   input=plistlib.dumps(prefs), check=True)
    try:
        with contextlib.ExitStack() as stack:
            if scenario != "idle":
                stack.enter_context(launch(probe, scenario))
            started = time.monotonic()
            process = stack.enter_context(launch(app / "Contents/MacOS/Wickwatch"))
            time.sleep(5)
            if holds(process.pid) != (scenario != "idle"):
                raise RuntimeError(f"{scenario}: unexpected power assertion after warm-up")
            initial = time.monotonic()
            readings = [sample(probe, process.pid)]
            deadline = initial + duration
            while time.monotonic() < deadline:
                time.sleep(min(5, max(0, deadline - time.monotonic())))
                readings.append(sample(probe, process.pid))
            elapsed = time.monotonic() - initial
            if process.poll() is not None or holds(process.pid) != (scenario != "idle"):
                raise RuntimeError(f"{scenario}: app exited or assertion changed")
        if holds(process.pid):
            raise RuntimeError(f"{scenario}: assertion still present after exit")
        first, last = readings[0], readings[-1]
        mib = 1024 ** 2
        return {
            "scenario": scenario, "sample_seconds": round(elapsed, 2), "samples": len(readings),
            "cpu_seconds": round(last[0] - first[0], 4),
            "child_cpu_seconds": round(last[1] - first[1], 4),
            "cpu_percent_one_core_including_children":
                round(100 * (last[0] - first[0] + last[1] - first[1]) / elapsed, 3),
            "rss_median_mib": round(statistics.median(row[2] for row in readings) / mib, 2),
            "footprint_median_mib": round(statistics.median(row[3] for row in readings) / mib, 2),
            "footprint_peak_sample_mib": round(max(row[3] for row in readings) / mib, 2),
            "footprint_change_mib": round((last[3] - first[3]) / mib, 2),
            "app_interrupt_wakeups": int(last[4] - first[4]),
            "cpu_seconds_through_warmup": round(first[0], 4),
            "warmup_seconds": round(initial - started, 2),
        }
    finally:
        subprocess.run(["/usr/bin/defaults", "delete", domain], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--seconds", type=int, default=60, help="sample time per scenario")
    parser.add_argument("--scenario", choices=["idle", "activity", "presence"], action="append")
    parser.add_argument("--theme", choices=["classic", "spongeBob", "titan", "onePiece", "naruto", "bleach"], action="append",
                        help="theme to measure, repeat to compare themes (default: classic)")
    args = parser.parse_args()
    if platform.system() != "Darwin" or args.seconds < 1:
        parser.error("run on macOS with a positive sampling duration")
    with tempfile.TemporaryDirectory(prefix="wickwatch-perf-") as folder:
        base = Path(folder)
        domain = "io.github.spongege.wickwatch.measure." + uuid.uuid4().hex
        app = base / "Wickwatch.app"
        subprocess.run(["/usr/bin/ditto", args.app, app], check=True)
        subprocess.run(["/usr/libexec/PlistBuddy", "-c", "Set CFBundleIdentifier " + domain,
                        app / "Contents/Info.plist"], check=True)
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", app], check=True)
        probe = build_probe(base)
        for theme in args.theme or ["classic"]:
            for scenario in args.scenario or ["idle", "presence", "activity"]:
                row = measure(app, probe, args.seconds, scenario, domain, theme)
                row.update(theme=theme, macos=platform.mac_ver()[0], arch=platform.machine())
                print(json.dumps(row, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
