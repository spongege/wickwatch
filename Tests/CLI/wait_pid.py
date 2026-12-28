"""Exercise --wait-pid against a real task and its macOS power assertion."""

import signal
import subprocess
import sys
import time


def run(*args):
    return subprocess.run([binary, "--wait-pid", *args], capture_output=True, timeout=10)


def holds_assertion(pid):
    snapshot = subprocess.check_output(["/usr/bin/pmset", "-g", "assertions"], text=True)
    return any(f"pid {pid}(" in line and "PreventUserIdleSystemSleep" in line
               and "Wickwatch session" in line for line in snapshot.splitlines())


def check_session(cancel):
    # cat stays alive until we explicitly close its input.
    task = subprocess.Popen(["/bin/cat"], stdin=subprocess.PIPE)
    watcher = subprocess.Popen([binary, "--wait-pid", str(task.pid)])
    try:
        deadline = time.monotonic() + 10
        while not holds_assertion(watcher.pid):
            assert watcher.poll() is None, "watcher exited before acquiring the assertion"
            assert time.monotonic() < deadline, "power assertion did not appear"
            time.sleep(0.05)

        if cancel:
            watcher.send_signal(signal.SIGINT)
            assert watcher.wait(timeout=5) == -signal.SIGINT
            assert task.poll() is None, "canceling the watch stopped its target"
        else:
            task.stdin.close()
            task.wait(timeout=5)
            assert watcher.wait(timeout=5) == 0
        assert not holds_assertion(watcher.pid), "watcher left a power assertion behind"
    finally:
        for process in (watcher, task):
            if process.poll() is None:
                process.kill()
            process.wait()
        task.stdin.close()


if __name__ == "__main__":
    binary = sys.argv[1]
    for args in ([], ["0"], ["-12"], ["1x"], ["2147483648"], ["1", "2"]):
        assert run(*args).returncode == 64, args
    assert run("2147483647").returncode == 69
    check_session(cancel=False)
    check_session(cancel=True)
    # A short-lived task may finish before or after the kernel subscription.
    with subprocess.Popen(["/usr/bin/true"]) as short:
        assert run(str(short.pid)).returncode in (0, 69)
    print("PID watch: argument errors, exit, cancellation and assertion release OK")
