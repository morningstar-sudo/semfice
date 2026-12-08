import os
import subprocess

import pytest

from conftest import OUT
from test_window import needs_display

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
LEFT, RIGHT, UP, DOWN, HOME, END, DEL = (chr(i) for i in range(1, 8))
BACK, ENTER, IME = "\x08", "\n", "\x10"


def run(tmp_path, keys, initial=None, name="doc.txt"):
    doc = tmp_path / name
    if initial is not None:
        doc.write_bytes(initial)
    script = tmp_path / "keys.bin"
    script.write_bytes(keys.encode())
    p = subprocess.run([EXE, "--script", str(script), str(doc)], cwd=tmp_path, timeout=30)
    assert not list(tmp_path.glob("crash-*.log"))
    return p.returncode, (doc.read_bytes() if doc.exists() else None)


def text(tmp_path, keys, initial=None):
    code, data = run(tmp_path, keys, initial)
    assert code == 0
    return data.decode()


def test_type_and_save_new_file(tmp_path):
    assert text(tmp_path, "Hello" + ENTER + "world") == "Hello\nworld"


def test_telex_and_vni(tmp_path):
    assert text(tmp_path, IME + "Tieengs Vieetj, dduwowcj!") == "Tiếng Việt, được!"
    (tmp_path / "doc.txt").unlink()
    assert text(tmp_path, IME + IME + "Tie6ng1 Vie6t5 2024") == "Tiếng Việt 2024"
    (tmp_path / "doc.txt").unlink()
    assert text(tmp_path, IME * 3 + "aas") == "aas"


def test_editing_keys(tmp_path):
    assert text(tmp_path, "abc" + LEFT + LEFT + "X") == "aXbc"
    assert text(tmp_path, HOME + DEL + END + "!", b"abc") == "bc!"
    assert text(tmp_path, END + BACK + BACK, "xệ✓".encode()) == "x"
    assert text(tmp_path, RIGHT + RIGHT + BACK, "đ✓z".encode()) == "đz"
    assert text(tmp_path, BACK + LEFT + UP + "a", b"") == "a"
    assert text(tmp_path, DEL + END + RIGHT + DOWN + "!", b"q") == "!"


def test_up_and_down_keep_the_column(tmp_path):
    assert text(tmp_path, END + DOWN + "X", b"mmmm\nmmmmmmmm\nmm") == "mmmm\nmmmmXmmmm\nmm"
    assert text(tmp_path, DOWN + DOWN + END + UP + UP + "Y", b"iiii\nii\niiiiii") == "iiYii\nii\niiiiii"


def test_wrapped_lines(tmp_path):
    long = b"word " * 80                      # wraps at 640 px
    out = text(tmp_path, DOWN + HOME + "|", long)
    at = out.index("|")
    assert 0 < at < len(long) and at % 5 == 0   # breaks after a space
    out = text(tmp_path, END + "|", long)
    assert out.index("|") == at - 1


def test_crlf_and_utf8_are_preserved(tmp_path):
    original = "dòng một\r\ndòng hai\r\n".encode()
    assert run(tmp_path, "", original) == (0, original)
    assert run(tmp_path, END + ENTER + "mới", original) == (0, "dòng một\r\nmới\r\ndòng hai\r\n".encode())


def test_non_utf8_file_is_never_overwritten(tmp_path):
    data = b"caf\xe9 latin-1\n"
    code, after = run(tmp_path, "x", data)
    assert code != 0 and after == data
    assert not list(tmp_path.glob("*.tmp"))


def test_unicode_file_name(tmp_path):
    code, data = run(tmp_path, "ok", name="tài liệu số 1.txt")
    assert (code, data) == (0, b"ok")


def test_large_document(tmp_path):
    original = ("Đây là một đoạn văn bản khá dài. " * 40 + "\n").encode() * 50
    out = text(tmp_path, DOWN * 30 + "Z", original)
    assert out.replace("Z", "", 1).encode() == original


@needs_display
def test_real_keyboard_path(tmp_path):
    doc = tmp_path / "typed.txt"
    p = subprocess.run([EXE, "--keytest", str(doc)], cwd=tmp_path, timeout=30)
    assert p.returncode == 0
    assert doc.read_text(encoding="utf-8") == "tiếng Việt\nx"
