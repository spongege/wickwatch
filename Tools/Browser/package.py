"""Package the optional controller installer and instructions as a release asset."""
from pathlib import Path
import hashlib
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
FILES = ("Tools/Browser/install.py", "Tools/Browser/bridge.py", "Tools/Browser/requirements.txt",
         "docs/remote/browser.md", "docs/remote/browser.zh-CN.md")


def main(version):
    archive = ROOT / "dist" / f"Wickwatch-{version}-Browser.zip"
    archive.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as target:
        for name in FILES:
            target.write(ROOT / name, name)
    with zipfile.ZipFile(archive) as package:
        if tuple(package.namelist()) != FILES or package.testzip() is not None:
            raise ValueError("Incomplete browser controller archive")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    archive.with_suffix(".zip.sha256").write_text(f"{digest}  {archive.name}\n", encoding="ascii")


if __name__ == "__main__":
    main(sys.argv[1])
