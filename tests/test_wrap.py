"""Wrap text in Excel: long text continues on more lines and the row grows to fit."""
import struct

from test_excel import ENTER, UP, button, excel, script, table
from test_freeze import records
from test_sort import at, sheet_of
from test_ui import ui  # noqa: F401

WRAP = 93
LONG = "the quick brown fox jumps over the lazy dog again and again"


def styles(path):
    data = path.read_bytes()
    count, pos, out = struct.unpack_from("<Q", data, 8)[0], 16, {}
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        if kind == 4:
            out[(row, col)] = struct.unpack_from("<I", data, pos + 16)[0]
        if kind == 5:
            out[("h", row)] = struct.unpack_from("<I", data, pos + 16)[0]
        pos += 16 + length
    return out


def test_wrap_sets_the_style_and_grows_the_row(ui, tmp_path):  # noqa: F811
    path = script(tmp_path, LONG + ENTER + UP + button(ui, WRAP))
    got = styles(path)
    assert got[(0, 0)] & 0x100000                                   # the wrap bit
    assert got[("h", 0)] >= 22 * 3                                  # three lines or more
    assert table(path) == [[LONG]]                                  # the text itself is untouched


def test_short_text_keeps_the_row(ui, tmp_path):  # noqa: F811
    path = script(tmp_path, "hi" + ENTER + UP + button(ui, WRAP))
    got = styles(path)
    assert got[(0, 0)] & 0x100000
    assert ("h", 0) not in got                                      # one line: nothing to grow


def test_a_second_press_turns_wrapping_off(ui, tmp_path):  # noqa: F811
    keys = LONG + ENTER + UP + button(ui, WRAP) + button(ui, WRAP)
    got = styles(script(tmp_path, keys))
    assert not got.get((0, 0), 0) & 0x100000
