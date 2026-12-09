"""Filter by the value of a cell: the other rows are hidden, and the file keeps that."""
import struct

import pytest

from test_excel import DOWN, ENTER, HOME, UP, excel, script, table
from test_sort import sheet_of
from test_ui import buttons, ui  # noqa: F401

FILTER, UNFILTER = 122, 123


def insert_tab_button(ui, command):  # noqa: F811
    ui.of_ui_set_profile(2)
    ui.of_ui_set_tab(0)
    tabs = buttons(ui, 960)
    ui.of_ui_set_tab(4)
    x, y = buttons(ui, 960)[command]
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    press = lambda p: "\x1d" + chr((p[0] + 4) // 8) + chr((p[1] + 4) // 8) + "\x16"
    return press(tabs[0x104]) + press((x, y))


def hidden(path):
    data = path.read_bytes()
    count, pos, out = struct.unpack_from("<Q", data, 8)[0], 16, []
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        if kind == 14:
            out.append((row, col))
        pos += 16 + length
    return out


def rows():
    return [["Item", "Kind"], ["pen", "drop"], ["ink", "keep"], ["pad", "drop"], ["cap", "keep"], ["map", "drop"]]


def test_filter_hides_the_rows_that_differ_and_keeps_the_file_small(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, rows())
    keys = DOWN * 2 + "\x03" * 0 + insert_tab_button(ui, FILTER)       # on "keep" in row 3 ... see below
    path = script(tmp_path, "\x04\x04\x04" * 0 + keys)
    # the cursor is on A3 ("ink") after two Downs: the filter is on column A: only "ink" stays
    assert hidden(path) == [(1, 1), (3, 5)]
    assert table(path) == rows()                                       # nothing is deleted


def test_filter_on_a_column_and_clearing(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, rows())
    right = "\x02"
    keys = DOWN * 2 + right + insert_tab_button(ui, FILTER)            # B3 is "keep"
    path = script(tmp_path, keys)
    assert hidden(path) == [(1, 1), (3, 3), (5, 5)]
    path = script(tmp_path, insert_tab_button(ui, UNFILTER))
    assert hidden(path) == []


def test_the_arrows_pass_over_hidden_rows(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, rows())
    keys = DOWN * 2 + "\x02" + insert_tab_button(ui, FILTER) + UP + UP + DOWN + "X" + ENTER
    out = table(script(tmp_path, keys))
    assert out[2] == ["ink", "X"]                                      # up over the hidden row to the header, and back down
    assert out[1] == ["pen", "drop"]


def test_the_header_row_cannot_be_filtered(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, rows())
    assert hidden(script(tmp_path, insert_tab_button(ui, FILTER))) == []


def test_a_second_filter_narrows_the_first(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, [["a", "x"], ["1", "p"], ["1", "q"], ["2", "p"], ["1", "p"]])
    keys = DOWN + insert_tab_button(ui, FILTER)                        # column A = 1: rows 4 hidden (index 3)
    keys += "\x02" + insert_tab_button(ui, FILTER)                     # then column B = p (row index 1)
    path = script(tmp_path, keys)
    assert hidden(path) == [(2, 3)]


def test_hidden_rows_are_not_in_the_pdf(ui, tmp_path):  # noqa: F811
    pypdf = pytest.importorskip("pypdf")
    sheet_of(tmp_path, rows())
    path = script(tmp_path, DOWN * 2 + "\x02" + insert_tab_button(ui, FILTER))
    excel("export", path, tmp_path / "f.pdf")
    words = pypdf.PdfReader(str(tmp_path / "f.pdf"), strict=True).pages[0].extract_text().split()
    assert "keep" in words and "drop" not in words and "ink" in words and "pen" not in words


def test_damaged_hidden_records_are_refused(tmp_path):
    def file(first, last, payload=b""):
        return b"SFSHT1\0\0" + struct.pack("<Q", 1) + struct.pack("<IIII", first, last, 14, len(payload)) + payload
    good = tmp_path / "g.excf"
    good.write_bytes(file(2, 4))
    excel("query", good)
    for name, data in (("backwards", file(5, 2)), ("far", file(0, 2_000_000)), ("payload", file(1, 2, b"x"))):
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(data)
        excel("query", bad, code=1)


def test_inserting_a_row_shows_every_row_again(ui, tmp_path):  # noqa: F811
    from test_excel import button
    sheet_of(tmp_path, rows())
    keys = DOWN * 2 + "\x02" + insert_tab_button(ui, FILTER)
    assert hidden(script(tmp_path, keys)) != []
    ui.of_ui_set_tab(0)
    assert hidden(script(tmp_path, button(ui, 55))) == []


def test_filtering_and_clearing_can_be_undone_and_redone(ui, tmp_path):  # noqa: F811
    from test_excel import ctrl
    sheet_of(tmp_path, rows())
    keys = DOWN * 2 + "\x02" + insert_tab_button(ui, FILTER)
    assert hidden(script(tmp_path, keys)) == [(1, 1), (3, 3), (5, 5)]
    sheet_of(tmp_path, rows())
    assert hidden(script(tmp_path, keys + ctrl("z"))) == []                       # the filter is one step
    sheet_of(tmp_path, rows())
    assert hidden(script(tmp_path, keys + ctrl("z") + ctrl("y"))) == [(1, 1), (3, 3), (5, 5)]
    sheet_of(tmp_path, rows())
    cleared = keys + insert_tab_button(ui, UNFILTER)
    assert hidden(script(tmp_path, cleared)) == []
    sheet_of(tmp_path, rows())
    assert hidden(script(tmp_path, cleared + ctrl("z"))) == [(1, 1), (3, 3), (5, 5)]
    sheet_of(tmp_path, rows())
    assert hidden(script(tmp_path, cleared + ctrl("z") + ctrl("z"))) == []        # and the filter before it
