"""Unpack a release zip and run what is inside it.

    python tests/smoke_package.py dist/<name>.zip
"""
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile


def main():
    package = os.path.abspath(sys.argv[1])
    with tempfile.TemporaryDirectory() as tmp:
        if os.name == "nt":
            zipfile.ZipFile(package).extractall(tmp)
        else:                       # unzip restores the executable bit
            subprocess.run(["unzip", "-q", package, "-d", tmp], check=True)
        root = os.path.join(tmp, "semfice")
        exe = os.path.join(root, "word.exe" if os.name == "nt" else "word")
        for needed in (exe, os.path.join(root, "assets", "fonts", "NotoSans-Regular.ttf"),
                       os.path.join(root, "assets", "fonts", "OFL.txt"),
                       os.path.join(root, "assets", "unicode", "grapheme.bin"),
                       os.path.join(root, "assets", "unicode", "linebreak.bin"),
                       os.path.join(root, "assets", "unicode", "nfc.bin"),
                       os.path.join(root, "LICENSE")):
            assert os.path.isfile(needed), needed
        assert not any(n.startswith(("demo", "crashtest")) for n in os.listdir(root))
        slides = os.path.join(root, "slides.exe" if os.name == "nt" else "slides")
        assert os.path.isfile(slides), slides

        work = os.path.join(tmp, "work")
        os.mkdir(work)
        keys = os.path.join(work, "keys")
        with open(keys, "wb") as fh:
            fh.write(b"\x10Tieengs Vieetj")
        doc = os.path.join(work, "a.txt")
        subprocess.run([exe, "--script", keys, doc], check=True, timeout=30, cwd=work)
        with open(doc, "rb") as fh:
            assert fh.read().decode() == "Tiếng Việt"

        pdf = os.path.join(work, "a.pdf")       # loads plugins/pdf
        subprocess.run([exe, "export", doc, pdf], check=True, timeout=30, cwd=work)
        with open(pdf, "rb") as fh:
            data = fh.read()
        assert data.startswith(b"%PDF-") and data.rstrip().endswith(b"%%EOF")

        if os.name == "nt" or (os.environ.get("DISPLAY") and shutil.which("unzip")):
            typed = os.path.join(work, "b.txt")
            subprocess.run([exe, "--keytest", typed], check=True, timeout=30, cwd=work)
            with open(typed, "rb") as fh:
                assert fh.read().decode() == "tiếng Việt\nx"
    print("package OK:", os.path.basename(package))


if __name__ == "__main__":
    main()
