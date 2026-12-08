"""Exchange clipboard text with an independent implementation.

These tests overwrite the clipboard, so they only run in CI or when
SEMFICE_CLIPBOARD_TEST=1 is set.
"""
import os
import shutil
import subprocess

import pytest

from test_word import EXE, ctrl, shift, text, RIGHT, END

allowed = bool(os.environ.get("CI") or os.environ.get("SEMFICE_CLIPBOARD_TEST"))
usable = os.name == "nt" or bool(os.environ.get("DISPLAY") and shutil.which("xclip"))
system_clipboard = pytest.mark.skipif(not (allowed and usable), reason="would touch the clipboard")

SMALL = "Sao chép: Tiếng Việt ✓\nhai dòng 🙂"
LARGE = "".join(f"dòng {i:06} của một đoạn rất dài\n" for i in range(27000))   # > 1 MB
assert len(LARGE.encode()) > 1_000_000


def other_set(data, tmp_path):
    if os.name == "nt":
        source = tmp_path / "set.txt"
        source.write_bytes(data.replace("\n", "\r\n").encode())
        subprocess.run(["powershell", "-NoProfile", "-Command",
                        f"Set-Clipboard -Value ([IO.File]::ReadAllText('{source}'))"], check=True, timeout=60)
    else:
        subprocess.run(["xclip", "-selection", "clipboard", "-i"], input=data.encode(), check=True,
                       timeout=30, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def other_get(tmp_path):
    if os.name == "nt":
        target = tmp_path / "get.txt"
        subprocess.run(["powershell", "-NoProfile", "-Command",
                        f"[IO.File]::WriteAllText('{target}', (Get-Clipboard -Raw))"], check=True, timeout=60)
        return target.read_bytes().decode().replace("\r\n", "\n")
    return subprocess.run(["xclip", "-selection", "clipboard", "-o"], capture_output=True,
                          check=True, timeout=30).stdout.decode()


@system_clipboard
@pytest.mark.parametrize("data", [SMALL, LARGE], ids=["small", "large"])
def test_paste_from_another_program(tmp_path, data):
    other_set(data, tmp_path)
    doc = tmp_path / "pasted.txt"
    p = subprocess.run([EXE, "--paste", str(doc)], cwd=tmp_path, timeout=60)
    assert p.returncode == 0
    assert doc.read_bytes() == data.encode()


@system_clipboard
@pytest.mark.parametrize("data", [SMALL, LARGE], ids=["small", "large"])
def test_another_program_reads_our_copy(tmp_path, data):
    doc = tmp_path / "source.txt"
    doc.write_bytes(data.encode())
    app = subprocess.Popen([EXE, "--copy", str(doc)], cwd=tmp_path, stdout=subprocess.PIPE)
    try:
        assert app.stdout.readline() == b"ready\n"
        assert other_get(tmp_path) == data
        assert other_get(tmp_path) == data          # a second transfer works too
    finally:
        app.kill()
        app.wait()


def test_cut_copy_paste_inside_the_app(tmp_path):
    select_two = shift(RIGHT) * 2
    assert text(tmp_path, select_two + ctrl("c") + END + ctrl("v") * 2, b"abcd") == "abcdabab"
    assert text(tmp_path, select_two + ctrl("x") + END + ctrl("v"), b"abcd") == "cdab"
    assert text(tmp_path, select_two + ctrl("x") + ctrl("z"), b"abcd") == "abcd"
    assert text(tmp_path, ctrl("v") + ctrl("x") + "!", b"abcd") == "!abcd"
    assert text(tmp_path, select_two + ctrl("c") + ctrl("a") + ctrl("v") + ctrl("z"), b"abcd") == "abcd"
