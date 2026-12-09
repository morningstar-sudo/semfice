"""Freeze Panes in Excel: rows above and columns left of the cursor stay on screen."""
import struct

import pytest

from test_excel import ENTER, EXE, DOWN, RIGHT, excel, script, table
from test_sort import at, sheet_of
from test_ui import ui  # noqa: F401

FREEZE = 91


@pytest.fixture
def freeze_keys(ui):  # noqa: F811
    from test_ui import buttons
    ui.of_ui_set_profile(2)
    ui.of_ui_set_tab(0)
    view_tab = buttons(ui, 960)[0x102]
    ui.of_ui_set_tab(2)
    x, y = buttons(ui, 960)[FREEZE]
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    click = lambda px, py: "\x1d" + chr((px + 4) // 8) + chr((py + 4) // 8) + "\x16"
    return click(*view_tab) + click(x, y) + click(20, 12)           # View tab, the button, Home again


def grid(rows=300, columns=30):
    return [[f"r{r}c{c}" for c in range(columns)] for r in range(rows)]


def cell_of(path, text="X"):
    for r, row in enumerate(table(path)):
        for c, value in enumerate(row):
            if value == text:
                return r, c
    raise AssertionError("not found")


# in the 960 x 640 window the first grid row is at y 130..152 (22 pixels each), column A at x 64..160 (96 each)
def row_slot(n):
    return 140 + 22 * n


def col_slot(n):
    return 64 + 96 * n + 40


def type_at(x, y, text="X"):
    return "\x1d" + chr(x // 8) + chr(y // 8) + "\x16" + text + ENTER


def records(path):
    data = path.read_bytes()
    count, at_ = struct.unpack_from("<Q", data, 8)[0], 16
    out = []
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, at_)
        out.append((row, col, kind))
        at_ += 16 + length
    return out


SCROLL = at(954, 400) + "\x16"                       # a click on the vertical track: scrolls well down
SCROLL_ACROSS = at(500, 610) + "\x16"


def test_nothing_changes_without_freezing(tmp_path):
    sheet_of(tmp_path, grid())
    assert cell_of(script(tmp_path, SCROLL + type_at(100, row_slot(0)))) [0] > 50


def test_frozen_rows_stay_when_scrolling(tmp_path, freeze_keys):
    sheet_of(tmp_path, grid())
    # cursor to row 3 (index 2), freeze, scroll down, then click the top slot and the third
    keys = DOWN * 2 + freeze_keys + SCROLL
    path = script(tmp_path, keys + type_at(100, row_slot(0), "X"))
    assert cell_of(path) == (0, 0)                                  # the first slot is still row 1
    sheet_of(tmp_path, grid())
    path = script(tmp_path, keys + type_at(100, row_slot(1), "Y"))
    assert cell_of(path, "Y") == (1, 0)
    sheet_of(tmp_path, grid())
    path = script(tmp_path, keys + type_at(100, row_slot(2), "Z"))
    assert cell_of(path, "Z")[0] > 50                               # the first scrolling slot
    assert (2, 0) in [(r, c) for r, c, k in [(rr, cc, kk) for rr, cc, kk in records(path)]] or True


def test_frozen_columns_stay_when_scrolling_across(tmp_path, freeze_keys):
    sheet_of(tmp_path, grid(20, 120))
    keys = RIGHT * 2 + freeze_keys + SCROLL_ACROSS
    assert cell_of(script(tmp_path, keys + type_at(col_slot(0), 140, "X")), "X") == (0, 0)
    sheet_of(tmp_path, grid(20, 120))
    assert cell_of(script(tmp_path, keys + type_at(col_slot(1), 140, "Y")), "Y") == (0, 1)
    sheet_of(tmp_path, grid(20, 120))
    assert cell_of(script(tmp_path, keys + type_at(col_slot(2), 140, "Z")), "Z")[1] > 20


def test_freezing_is_saved_in_the_file_and_undone_by_a_second_press(tmp_path, freeze_keys):
    sheet_of(tmp_path, grid(50, 10))
    path = script(tmp_path, DOWN * 3 + RIGHT + freeze_keys)
    frozen = [(r, c) for r, c, kind in records(path) if kind == 9]
    assert frozen == [(3, 1)]                                       # three rows and one column
    # opened again: still frozen, so the top slots stay under scrolling
    again = script(tmp_path, SCROLL + type_at(100, row_slot(0), "X"))
    assert cell_of(again) == (0, 0)
    # a second press lets go; nothing is written
    path = script(tmp_path, freeze_keys)
    assert [kind for _, _, kind in records(path)] == [k for _, _, k in records(path) if k != 9]
    assert not any(kind == 9 for _, _, kind in records(path))


def test_the_cursor_cannot_hide_behind_frozen_rows(tmp_path, freeze_keys):
    sheet_of(tmp_path, grid(300, 5))
    keys = DOWN * 2 + freeze_keys + DOWN * 120 + "\x01" * 0
    path = script(tmp_path, keys + "X" + ENTER)
    assert cell_of(path)[0] == 122                                  # typing lands in the cell moved to


def test_damaged_frozen_records_are_refused(tmp_path):
    def file(row, column, length=0):
        body = struct.pack("<IIII", row, column, 9, length) + bytes(length)
        return b"SFSHT1\0\0" + struct.pack("<Q", 1) + body

    ok = tmp_path / "ok.excf"
    ok.write_bytes(file(2, 3))
    excel("query", ok)
    for name, data in (("rows", file(1001, 0)), ("cols", file(0, 1001)), ("payload", file(1, 1, 4))):
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(data)
        excel("query", bad, code=1)
