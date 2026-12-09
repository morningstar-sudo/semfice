"""Zoom in Excel's status bar: what is drawn changes, what is saved does not."""
import struct

from test_excel import ENTER, excel, script, table
from test_freeze import cell_of, type_at
from test_sort import sheet_of

# 960 x 640 window: the slider sits left of the input method button
PLUS = "\x1d" + chr(812 // 8) + chr(628 // 8) + "\x16"
MINUS = "\x1d" + chr(696 // 8) + chr(628 // 8) + "\x16"


def grid():
    return [[f"r{r}c{c}" for c in range(8)] for r in range(30)]


def test_zoom_in_widens_the_columns_you_click(tmp_path):
    sheet_of(tmp_path, grid())
    # at 100% x=170 is column B (A is 64..160); at 125% column A is 64..184
    assert cell_of(script(tmp_path, type_at(170, 140, "X")), "X") == (0, 1)
    sheet_of(tmp_path, grid())
    assert cell_of(script(tmp_path, PLUS + type_at(170, 140, "X")), "X") == (0, 0)


def test_zoom_out_narrows_them(tmp_path):
    sheet_of(tmp_path, grid())
    # at 75% column A is 64..136, B 136..208
    assert cell_of(script(tmp_path, MINUS + type_at(170, 140, "X")), "X") == (0, 1)
    sheet_of(tmp_path, grid())
    assert cell_of(script(tmp_path, MINUS + type_at(140, 140, "X")), "X") == (0, 1)
    sheet_of(tmp_path, grid())
    assert cell_of(script(tmp_path, MINUS + type_at(130, 140, "X")), "X") == (0, 0)


def test_the_zoom_is_not_saved_in_the_file(tmp_path):
    sheet_of(tmp_path, grid())
    plain = script(tmp_path, "").read_bytes()
    sheet_of(tmp_path, grid())
    assert script(tmp_path, PLUS + PLUS).read_bytes() == plain


def test_pressing_plus_past_the_end_is_harmless(tmp_path):
    sheet_of(tmp_path, grid())
    keys = PLUS * 3 + "\x1d" + chr(0) + chr(0) + "\x16"
    script(tmp_path, keys)           # smoke test: the presses past the end are harmless
    assert table(tmp_path / "s.excf")[0][0] == "r0c0"
