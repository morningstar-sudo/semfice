"""Character formatting and the native .adoc file."""
import struct

import pytest

from test_cli import cli
from test_word import END, HOME, ENTER, BACK, RIGHT, ctrl, shift, run

BOLD, ITALIC, UNDER = 1, 2, 4
LARGE, HUGE, SMALL = 1 << 3, 2 << 3, 7 << 3        # 24, 32 and 14 px


def parse(data):
    assert data[:8] == b"SFDOC1\0\0"
    size = struct.unpack_from("<Q", data, 8)[0]
    text = data[16:16 + size].decode()
    count = struct.unpack_from("<I", data, 16 + size)[0]
    assert len(data) == 20 + size + 8 * count
    runs, at = [], 0
    for i in range(count):
        length, style = struct.unpack_from("<II", data, 20 + size + 8 * i)
        runs.append((data[16 + at:16 + at + length].decode(), style))
        at += length
    assert at == size
    return text, runs


def build(text, runs):
    raw = text.encode()
    table = b"".join(struct.pack("<II", len(t.encode()), s) for t, s in runs)
    return b"SFDOC1\0\0" + struct.pack("<Q", len(raw)) + raw + struct.pack("<I", len(runs)) + table


def doc(tmp_path, keys, initial=None):
    code, data = run(tmp_path, keys, initial, name="d.adoc")
    assert code == 0
    return parse(data)


def select(n):
    return shift(RIGHT) * n


def test_new_adoc_file_is_native(tmp_path):
    assert doc(tmp_path, "hello") == ("hello", [("hello", 0)])
    (tmp_path / "d.adoc").unlink()
    assert doc(tmp_path, "") == ("", [])


def test_toggle_on_a_selection(tmp_path):
    base = build("hello world", [("hello world", 0)])
    assert doc(tmp_path, select(5) + ctrl("b"), base)[1] == [("hello", BOLD), (" world", 0)]
    assert doc(tmp_path, select(5) + ctrl("b") + ctrl("b"), base)[1] == [("hello world", 0)]
    assert doc(tmp_path, select(5) + ctrl("b") + ctrl("i") + ctrl("u"), base)[1] == [
        ("hello", BOLD | ITALIC | UNDER), (" world", 0)]
    # a partly bold selection becomes fully bold first
    mixed = build("abcd", [("ab", BOLD), ("cd", 0)])
    assert doc(tmp_path, select(4) + ctrl("b"), mixed)[1] == [("abcd", BOLD)]
    assert doc(tmp_path, select(4) + ctrl("b") + ctrl("z"), mixed)[1] == [("ab", BOLD), ("cd", 0)]


def test_size_up_and_down(tmp_path):
    base = build("ab", [("a", 0), ("b", SMALL)])
    assert doc(tmp_path, select(2) + ctrl("g"), base)[1] == [("a", LARGE), ("b", 0)]
    assert doc(tmp_path, select(2) + ctrl("g") * 9, base)[1] == [("ab", 3 << 3)]
    assert doc(tmp_path, select(2) + ctrl("k") * 9, base)[1] == [("ab", 6 << 3)]


def test_typing_style(tmp_path):
    (tmp_path / "d.adoc").unlink(missing_ok=True)
    keys = "a" + ctrl("b") + "bc" + ctrl("b") + "d"
    assert doc(tmp_path, keys) == ("abcd", [("a", 0), ("bc", BOLD), ("d", 0)])
    base = build("xy", [("x", ITALIC), ("y", 0)])
    # new text continues the style before the cursor
    assert doc(tmp_path, RIGHT + "z", base)[1] == [("xz", ITALIC), ("y", 0)]
    # replacing a selection keeps its style
    assert doc(tmp_path, select(1) + "Q", base)[1] == [("Q", ITALIC), ("y", 0)]
    assert doc(tmp_path, END + ctrl("g") + ENTER + "T" + BACK + "U", base)[1][-1] == ("\nU", LARGE)


def test_vietnamese_input_in_bold(tmp_path):
    (tmp_path / "d.adoc").unlink(missing_ok=True)
    assert doc(tmp_path, "\x10" + ctrl("b") + "Tieengs") == ("Tiếng", [("Tiếng", BOLD)])


def test_find_replace_keeps_formatting(tmp_path):
    base = build("cat dog cat", [("cat", BOLD), (" dog ", 0), ("cat", HUGE)])
    p = tmp_path / "d.adoc"
    p.write_bytes(base)
    assert cli(tmp_path, "edit", p, "cat", "ox").returncode == 0
    assert parse(p.read_bytes()) == ("ox dog ox", [("ox", BOLD), (" dog ", 0), ("ox", HUGE)])
    assert cli(tmp_path, "read", p).stdout == b"ox dog ox"


def test_plain_text_file_stays_plain(tmp_path):
    code, data = run(tmp_path, select(2) + ctrl("b"), b"abc", name="p.txt")
    assert (code, data) == (0, b"abc")


@pytest.mark.parametrize("damage", [
    lambda d: d[:-1], lambda d: d + b"x",
    lambda d: d[:8] + struct.pack("<Q", 1 << 40) + d[16:],
    lambda d: d[:-8] + struct.pack("<II", 999, 0),
    lambda d: d[:-4] + struct.pack("<I", 200),
    lambda d: d.replace(b"abc", b"a\xffc"),
])
def test_damaged_adoc_is_refused_and_untouched(tmp_path, damage):
    bad = damage(build("abc", [("abc", BOLD)]))
    code, after = run(tmp_path, "x", bad, name="bad.adoc")
    assert code != 0 and after == bad


def test_clicking_and_wrapping_with_large_text(tmp_path):
    words = "word " * 60
    base = build(words, [(words, 3 << 3)])           # 44 px: far fewer per line
    text, _ = doc(tmp_path, "\x04" + HOME + "|", base)
    assert 0 < text.index("|") < 40
