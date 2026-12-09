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


SIZE_UP, SIZE_DOWN = 94, 95


def test_larger_text_grows_the_row_and_each_press_steps(ui, tmp_path):  # noqa: F811
    keys = "big" + ENTER + UP + button(ui, SIZE_UP)
    got = styles(script(tmp_path, keys))
    assert got[(0, 0)] >> 21 & 3 == 2                               # usual -> large
    assert got[("h", 0)] >= 26                                      # 18 pixels and some air
    got = styles(script(tmp_path, "big" + ENTER + UP + button(ui, SIZE_UP) * 2))
    assert got[(0, 0)] >> 21 & 3 == 3                               # huge
    assert got[("h", 0)] >= 32                                      # 24 pixels and some air
    got = styles(script(tmp_path, "big" + ENTER + UP + button(ui, SIZE_UP) * 9))
    assert got[(0, 0)] >> 21 & 3 == 3                               # and no further


def test_smaller_text_and_back(ui, tmp_path):  # noqa: F811
    got = styles(script(tmp_path, "s" + ENTER + UP + button(ui, SIZE_DOWN)))
    assert got[(0, 0)] >> 21 & 3 == 1                               # small
    got = styles(script(tmp_path, "s" + ENTER + UP + button(ui, SIZE_DOWN) + button(ui, SIZE_UP)))
    assert got.get((0, 0), 0) >> 21 & 3 == 0                        # usual again


VTOP, VMID, VBOT = 106, 107, 108


def test_vertical_alignment_buttons(ui, tmp_path):  # noqa: F811
    for command, field in ((VTOP, 1), (VMID, 2)):
        got = styles(script(tmp_path, "x" + ENTER + UP + button(ui, command)))
        assert got[(0, 0)] >> 23 & 3 == field
    got = styles(script(tmp_path, "x" + ENTER + UP + button(ui, VTOP) + button(ui, VBOT)))
    assert got.get((0, 0), 0) >> 23 & 3 == 0                        # bottom is the default again
    keys = "x" + ENTER + UP + button(ui, VMID) + button(ui, WRAP) + button(ui, SIZE_UP)
    assert styles(script(tmp_path, keys))[(0, 0)] == (2 << 23) | 0x100000 | (2 << 21)   # all three kept


CELL_SERIF = 110


def test_serif_cells_toggle_and_reach_the_pdf(ui, tmp_path):  # noqa: F811
    got = styles(script(tmp_path, "Text" + ENTER + UP + button(ui, CELL_SERIF)))
    assert got[(0, 0)] == 0x2000000
    got = styles(script(tmp_path, "Text" + ENTER + UP + button(ui, CELL_SERIF) * 2, name="twice.excf"))
    assert got.get((0, 0), 0) == 0
    serif = script(tmp_path, "Text" + ENTER + UP + button(ui, CELL_SERIF), name="serif.excf")
    plain = script(tmp_path, "Text" + ENTER, name="plain.excf")
    excel("export", serif, tmp_path / "serif.pdf")
    excel("export", plain, tmp_path / "plain.pdf")
    assert b"NotoSerif" in (tmp_path / "serif.pdf").read_bytes()
    assert b"NotoSerif" not in (tmp_path / "plain.pdf").read_bytes()
