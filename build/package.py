#!/usr/bin/env python3
"""Release build of one target, packed as dist/<os>_<arch>_<version>.zip.

    python build/package.py win64|linux
"""
import os
import re
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OS_NAME = {"win64": "windows", "linux": "linux"}
ARCH = "x86_64"
APPS = ["word", "excel", "slides"]          # demo and crashtest are test tools


def version():
    with open(os.path.join(ROOT, "VERSION"), encoding="ascii") as fh:
        value = fh.read().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", value):
        sys.exit(f"VERSION must look like 1.2.3, got {value!r}")
    return value


def add(archive, source, name, executable=False):
    info = zipfile.ZipInfo.from_file(source, "semfice/" + name)
    info.create_system = 3          # Unix, so unzip restores the mode
    info.external_attr = (0o100755 if executable else 0o100644) << 16
    info.compress_type = zipfile.ZIP_DEFLATED
    with open(source, "rb") as fh:
        archive.writestr(info, fh.read())


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in OS_NAME:
        sys.exit(__doc__)
    target = sys.argv[1]
    subprocess.run([sys.executable, os.path.join(ROOT, "build", "build.py"), target, "--release"],
                   check=True)
    os.makedirs(os.path.join(ROOT, "dist"), exist_ok=True)
    path = os.path.join(ROOT, "dist", f"{OS_NAME[target]}_{ARCH}_{version()}.zip")
    with zipfile.ZipFile(path, "w") as archive:
        for app in APPS:
            name = app + (".exe" if target == "win64" else "")
            add(archive, os.path.join(ROOT, "out", target, name), name, executable=True)
        suffix = ".dll" if target == "win64" else ".so"
        plugins = os.path.join(ROOT, "out", target, "plugins")
        for f in sorted(os.listdir(plugins)):
            if f.endswith(suffix):
                add(archive, os.path.join(plugins, f), "plugins/" + f)
        assets = os.path.join(ROOT, "assets")
        for folder, _, files in sorted(os.walk(assets)):
            for f in sorted(files):
                full = os.path.join(folder, f)
                add(archive, full, os.path.relpath(full, ROOT).replace(os.sep, "/"))
        for doc in ("LICENSE", "THIRD_PARTY.md", "README.md", "VERSION"):
            add(archive, os.path.join(ROOT, doc), doc)
    print(path)


if __name__ == "__main__":
    main()
