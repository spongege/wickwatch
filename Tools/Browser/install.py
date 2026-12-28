"""Install the optional browser controller under a dedicated, user-owned path."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import tarfile
import tempfile
from urllib.request import urlopen
import venv

REVISION = "a8dfd6a3ea3c74244f5ebdaa5a7f1023007a7820"  # noVNC v1.6.0
ARCHIVE_SHA256 = "ebb8eabcd3670ce1a02e4025f03976826c289121cf631183647bd8325b003403"


def install_viewer(folder, archive):
    url = "https://codeload.github.com/novnc/noVNC/tar.gz/" + REVISION
    with urlopen(url, timeout=30) as response, archive.open("wb") as output:
        shutil.copyfileobj(response, output)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != ARCHIVE_SHA256:
        raise ValueError("noVNC download did not match its pinned SHA-256")
    with tarfile.open(archive, "r:gz") as package:
        for entry in package:
            parts = PurePosixPath(entry.name).parts
            if not entry.isfile() or len(parts) < 2 or parts[0] != "noVNC-" + REVISION or ".." in parts:
                continue
            # Keep upstream notices and only the files used by the full viewer.
            if (parts[1] not in {"app", "core", "vendor", "AUTHORS", "LICENSE.txt", "vnc.html", "package.json"}
                    and not (parts[1] == "docs" and parts[-1].startswith("LICENSE."))):
                continue
            target = folder.joinpath(*parts[1:])
            target.parent.mkdir(parents=True, exist_ok=True)
            with package.extractfile(entry) as source, target.open("wb") as output:
                shutil.copyfileobj(source, output)
    (folder / "defaults.json").write_text(json.dumps({"resize": "scale"}), encoding="utf-8")
    (folder / "mandatory.json").write_text(json.dumps({
        "host": "", "port": 0, "path": "websockify", "encrypt": False, "password": "", "reconnect": False
    }), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default = Path.home() / ".local" / "share" / "wickwatch-browser" / "1.6.0-0.13.0"
    parser.add_argument("--destination", type=Path, default=default, help="new installation directory")
    parser.add_argument("--connect", metavar="MAC", help="open the controller for this Mac after installing")
    args = parser.parse_args()
    dest = args.destination.expanduser().absolute()
    if sys.version_info < (3, 10):
        parser.error("Python 3.10 or later is required")
    try:
        dest.mkdir(mode=0o700, parents=True, exist_ok=False)
    except FileExistsError:
        existing = dest / "bin" / "wickwatch-browser"
        if args.connect and existing.is_file():
            os.execv(existing, [existing, args.connect])
        parser.error(f"{dest} already exists; use its bin/wickwatch-browser or choose a new destination")
    try:
        with tempfile.TemporaryDirectory(prefix="wickwatch-viewer-") as scratch:
            install_viewer(dest / "viewer", Path(scratch) / "novnc.tar.gz")
        venv.EnvBuilder(with_pip=True).create(dest / "venv")
        source = Path(__file__).resolve().parent
        subprocess.run([dest / "venv/bin/python", "-m", "pip", "--isolated", "install",
                        "--index-url", "https://pypi.org/simple", "--only-binary=:all:",
                        "--no-deps", "--require-hashes", "-r", source / "requirements.txt"], check=True)
        shutil.copyfile(source / "bridge.py", dest / "bridge.py")
        command = dest / "bin" / "wickwatch-browser"
        command.parent.mkdir()
        command.write_text('#!/bin/sh\nbase=$(CDPATH= cd "$(dirname "$0")/.." && pwd) || exit 1\n'
                           'exec "$base/venv/bin/python" -I "$base/bridge.py" "$@"\n', encoding="utf-8")
        command.chmod(0o755)
        print(f"Installed {command}", flush=True)
    except BaseException:
        # We created this directory exclusively in this invocation.
        shutil.rmtree(dest)
        raise
    if args.connect:
        os.execv(command, [command, args.connect])


if __name__ == "__main__":
    main()
