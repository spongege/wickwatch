"""Exercise timed assertions on macOS and verify existing command passthrough."""

import signal
import subprocess
import sys
import time


def assertion_types(pid):
    snapshot = subprocess.check_output(["/usr/bin/pmset", "-g", "assertions"],
                                       text=True, timeout=10)
    owned = [line for line in snapshot.splitlines() if f"pid {pid}(" in line]
    kinds = ("PreventUserIdleSystemSleep", "PreventUserIdleDisplaySleep")
    return {kind for kind in kinds if any(kind in line for line in owned)}


def wait_for_types(pid, expected, timeout):
    deadline = time.monotonic() + timeout
    while True:
        observed = assertion_types(pid)
        if observed == expected:
            return
        assert time.monotonic() < deadline, (pid, expected, observed)
        time.sleep(0.05)


def check_timed(binary, display):
    # An abbreviated real session covers natural expiration. The longer one is
    # interrupted to cover the presentation use case without waiting an hour.
    args = ["1h", "--display"] if display else ["4s"]
    started = time.monotonic()
    process = subprocess.Popen([binary, "--for", *args])
    try:
        expected = {"PreventUserIdleSystemSleep"}
        if display:
            expected.add("PreventUserIdleDisplaySleep")
        wait_for_types(process.pid, expected, timeout=8)
        if display:
            process.send_signal(signal.SIGINT)
            assert process.wait(timeout=5) == -signal.SIGINT
        else:
            assert process.wait(timeout=10) == 0
            assert time.monotonic() - started >= 3.75, "timed session ended early"
        wait_for_types(process.pid, set(), timeout=3)
    finally:
        if process.poll() is None:
            process.kill()
        process.wait()


def check_commands(binary):
    def run(*args):
        return subprocess.run([binary, *args], capture_output=True, text=True, timeout=10)

    help_text = run("--help")
    assert help_text.returncode == 0 and "--for" in help_text.stdout
    for args in [(), ("0",), ("13h",), ("1s", "--unknown"), ("--display",),
                 ("1s", "--display", "--display")]:
        result = run("--for", *args)
        assert result.returncode == 64 and "--for" in result.stderr, args
    assert run("--run").returncode == 64
    # These are literal arguments to the user's command, including an option name.
    result = run("--run", "/bin/sh", "-c", 'printf "%s\\n" "$@"; exit 23',
                 "sh", "two words", "--display")
    assert (result.returncode, result.stdout) == (23, "two words\n--display\n")
    assert run("--run", "/nonexistent/wickwatch-cli-test").returncode == 127


if __name__ == "__main__":
    binary = sys.argv[1]
    check_commands(binary)
    check_timed(binary, display=False)
    check_timed(binary, display=True)
    print("Timed CLI expiration, cancellation, assertion types and command passthrough OK")
