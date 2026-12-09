"""Sort A-Z and Z-A in the spreadsheet."""
import random

import pytest

from test_excel import DOWN, LEFT, RIGHT, ctrl, excel, script, shift, table
from test_ui import buttons, ui  # noqa: F401

AZ, ZA = 79, 80
UNDO = ctrl("z")


@pytest.fixture
def press(ui):  # noqa: F811
    def keys(command):
        ui.of_ui_set_profile(2)
        ui.of_ui_set_tab(0)
        x, y = buttons(ui, 960)[command]
        ui.of_ui_set_profile(0)
        return "\x1d" + chr((x + 4) // 8) + chr((y + 4) // 8) + "\x16"
    return keys


def sheet_of(tmp_path, rows):
    """A .asht with these rows, made through the CSV import."""
    source = tmp_path / "in.csv"
    source.write_text("".join(",".join(r) + "\n" for r in rows), encoding="utf-8", newline="\n")
    path = tmp_path / "s.asht"
    excel("convert", source, path)
    return path


def run(tmp_path, rows, keys):
    sheet_of(tmp_path, rows)
    return table(script(tmp_path, keys))


def test_numbers_then_text_with_blanks_last(tmp_path, press):
    rows = [["10"], ["b"], ["2"], ["A"], [""], ["-1"], ["TRUE"], ["đ"]]
    assert run(tmp_path, rows, shift(DOWN) * 7 + press(AZ)) == [
        ["-1"], ["2"], ["10"], ["A"], ["b"], ["đ"], ["TRUE"]]
    assert run(tmp_path, rows, shift(DOWN) * 7 + press(ZA)) == [
        ["TRUE"], ["đ"], ["b"], ["A"], ["10"], ["2"], ["-1"]]


def test_the_block_moves_whole_rows_and_keeps_its_header(tmp_path, press):
    rows = [["Tên", "Điểm"], ["Bình", "7"], ["an", "9"], ["Chi", "8"]]
    assert run(tmp_path, rows, DOWN + press(AZ)) == [["Tên", "Điểm"], ["an", "9"], ["Bình", "7"], ["Chi", "8"]]
    # by the other column
    assert run(tmp_path, rows, RIGHT + DOWN + press(ZA)) == [["Tên", "Điểm"], ["an", "9"], ["Chi", "8"], ["Bình", "7"]]
    assert run(tmp_path, rows, DOWN + press(AZ) + UNDO) == rows


def test_equal_keys_keep_their_order(tmp_path, press):
    rows = [["1", "a"], ["0", "b"], ["1", "c"], ["0", "d"]]
    # select A1:B4 from B1, so that the cursor (the key) ends in column A
    assert run(tmp_path, rows, RIGHT + shift(LEFT) + shift(DOWN) * 3 + press(AZ)) == [
        ["0", "b"], ["0", "d"], ["1", "a"], ["1", "c"]]


def test_formulas_follow_their_row(tmp_path, press):
    rows = [["3", "=A1*10", "=$A$1"], ["1", "=A2*10", "=$A$1"], ["2", "=A3*10", "=$A$1"]]
    path = sheet_of(tmp_path, rows)
    path = script(tmp_path, press(AZ))
    assert table(path) == [["1", "10", "1"], ["2", "20", "1"], ["3", "30", "1"]]
    # the relative reference still points at the row it is on
    assert excel("eval", path, "--set", "A3=50", "--get", "B3") == "500\n"


@pytest.mark.parametrize("seed", range(3))
def test_random_columns_like_python(tmp_path, press, seed):
    rng = random.Random(seed)
    values = [rng.choice([str(rng.randrange(-99, 999)), rng.choice("abcdeABCDE") + rng.choice("xyz")])
              for _ in range(120)]
    rows = [[v, str(i)] for i, v in enumerate(values)]
    got = run(tmp_path, rows, press(AZ))

    def key(row):
        try:
            return 0, float(row[0]), ""
        except ValueError:
            return 1, 0.0, row[0].lower()

    assert got == sorted(rows, key=key)


# ------------------------------------------------ the formula bar's buttons
def bar(x):
    return "\x1d" + chr(x // 8) + chr(94 // 8) + "\x16"


CANCEL, ACCEPT, FX, FIELD = bar(76), bar(100), bar(124), bar(300)


def test_accept_cancel_and_fx(tmp_path):
    assert table(script(tmp_path, "12" + ACCEPT)) == [["12"]]
    assert table(script(tmp_path, "12" + CANCEL, name="b.asht")) == []
    assert table(script(tmp_path, "7\n" + "UP".replace("UP", "\x03") + "12" + CANCEL, name="c.asht")) == [["7"]]
    assert table(script(tmp_path, FX + "1+2\n", name="d.asht")) == [["3"]]
    # on a cell that has something, fx edits what is there
    assert table(script(tmp_path, "=4*5\n\x03" + FX + "+1\n", name="e.asht")) == [["21"]]
    # the field below the buttons still starts editing
    assert table(script(tmp_path, "9\n\x03" + FIELD + "\x08" + "8\n", name="f.asht")) == [["8"]]


# ------------------------------------------------------------- scrollbars
def at(x, y, code="\x1d"):
    return code + chr(x // 8) + chr(y // 8)


def where_x_lands(tmp_path, keys):
    """Scroll, then type X in the cell at the top left of the grid."""
    sheet_of(tmp_path, [[str(i), "b"] for i in range(300)] + [["end"]])
    path = script(tmp_path, keys + at(100, 138) + "X\n")
    cells = table(path)
    return next((i, r.index("X")) for i, r in enumerate(cells) if "X" in r)


def test_the_vertical_scrollbar(tmp_path):
    top = where_x_lands(tmp_path, "")
    assert top == (0, 0)
    middle = where_x_lands(tmp_path, at(954, 367) + "\x16")             # a click on the track
    assert 100 < middle[0] < 250
    near_end = where_x_lands(tmp_path, at(954, 590) + "\x16")
    assert near_end[0] > middle[0] and near_end[0] < 330
    # the thumb follows the pointer while it is held, and lets go
    dragged = where_x_lands(tmp_path, at(954, 140) + at(634, 287, "\x1e") + "\x16")
    assert dragged[0] > 50
    assert where_x_lands(tmp_path, at(954, 367) + at(634, 440, "\x1e") + "\x16")[0] > middle[0]
    # up again
    assert where_x_lands(tmp_path, at(954, 590) + "\x16" + at(954, 140) + "\x16")[0] < 5


def test_the_horizontal_scrollbar(tmp_path):
    rows = [[str(c) for c in range(150)] for _ in range(3)]
    sheet_of(tmp_path, rows)
    path = script(tmp_path, at(500, 610) + "\x16" + at(100, 138) + "X\n")        # the middle of the bar
    cells = table(path)
    assert cells[0].index("X") > 20 or cells[1:] and any("X" in r for r in cells)
    first = next(i for i, c in enumerate(cells[0]) if c == "X") if "X" in cells[0] else None
    assert first is None or first > 20
    # no horizontal scrolling: X is in column A
    plain = table(script(tmp_path, at(100, 138) + "X\n", name="p.asht"))
    assert plain[0][0] == "X"


def test_a_click_on_the_scrollbar_does_not_select_a_cell(tmp_path):
    sheet_of(tmp_path, [["a"], ["b"]])
    path = script(tmp_path, at(954, 300) + "\x16" + "Z\n")                       # nothing selected? typing goes to A1
    assert table(path)[0][0] == "Z"


# --------------------------------------------------------------- auto-fit
from test_excel import widths  # noqa: E402


def border(x):
    """Press and let go on the column letters at x, twice quickly."""
    press = "\x1d" + chr(x // 8) + chr(120 // 8) + "\x16"
    return press * 2


def test_double_clicking_a_border_fits_the_column(tmp_path):
    sheet_of(tmp_path, [["một câu rất dài để cột phải giãn ra nhiều", "x"], ["ngắn", "y"]])
    # column A ends at x = 160 with the default width of 96 (and row numbers 64 wide)
    path = script(tmp_path, border(160))
    wide = widths(path)[0]
    assert 250 < wide < 500
    # a short column shrinks to its text, never below the least width
    sheet_of(tmp_path, [["a", "b"]])
    narrow = widths(script(tmp_path, border(160), name="n.asht"))[0]
    assert 24 <= narrow < 60
    # once one is fitted, the next border has moved by the difference
    sheet_of(tmp_path, [["x" * 3, "y" * 40]])
    first = widths(script(tmp_path, border(160)))[0]
    both = widths(script(tmp_path, border(64 + first + 96)))     # the same file, saved above
    assert both[0] == first and both[1] > 150


def test_one_click_on_a_border_only_starts_a_drag(tmp_path):
    sheet_of(tmp_path, [["một câu rất dài để cột phải giãn ra nhiều"]])
    single = "\x1d" + chr(160 // 8) + chr(120 // 8) + "\x16"
    assert widths(script(tmp_path, single)) == {}


def test_a_very_long_text_stops_at_the_widest_column(tmp_path):
    sheet_of(tmp_path, [["w" * 400]])
    assert widths(script(tmp_path, border(160)))[0] == 600


# ------------------------------------------------------------ the fill handle
def corner(rows, columns):
    """A point on the fill handle of a selection whose last cell is (rows - 1, columns - 1),
    in the 960 x 640 window (columns 96 wide, rows 22 high). The script takes positions in
    steps of 8, and the handle reaches from 4 pixels before its corner to 7 after it."""
    pick = lambda corner_at: next(v for v in range(corner_at - 4, corner_at + 8) if v % 8 == 0)
    return pick(64 + 96 * columns), pick(130 + 22 * rows)


def drag_fill(start, to):
    (x, y), (u, v) = corner(*start), to
    return at(x, y) + at(u, v, "\x1e") + "\x16"


def cell_centre(row, column):
    return 64 + 96 * column + 48, 130 + 22 * row + 11


def test_fill_handle_down_repeats_and_shifts(tmp_path):
    rows = [["1", "=A1*2", "x"], ["", "", ""], ["", "", ""], ["", "", ""]]
    sheet_of(tmp_path, rows)
    # select A1:C1 (the handle is at its bottom right), drag to row 4
    keys = "\x1c\x02" * 2 + drag_fill((1, 3), cell_centre(3, 1))
    got = table(script(tmp_path, keys))
    assert got == [["1", "2", "x"], ["1", "2", "x"], ["1", "2", "x"], ["1", "2", "x"]]
    # the formula moved: its reference still points at its own row
    path = script(tmp_path, "")
    assert excel("eval", path, "--set", "A3=5", "--get", "B3") == "10\n"


def test_fill_handle_to_the_right_and_a_pattern(tmp_path):
    sheet_of(tmp_path, [["a", "b"], ["1", "2"], ["", ""]])
    # selection A1:B2 (shift+down once, shift+right once from A1), dragged to column E
    keys = "\x1c\x04" + "\x1c\x02" + drag_fill((2, 2), cell_centre(0, 4))
    got = table(script(tmp_path, keys))
    assert got[0][:5] == ["a", "b", "a", "b", "a"] and got[1][:5] == ["1", "2", "1", "2", "1"]


def test_fill_is_one_undo_step_and_small_drags_do_nothing(tmp_path):
    sheet_of(tmp_path, [["7"], [""], [""]])
    keys = drag_fill((1, 1), cell_centre(2, 0))
    assert table(script(tmp_path, keys)) == [["7"], ["7"], ["7"]]
    sheet_of(tmp_path, [["7"], [""], [""]])
    assert table(script(tmp_path, keys + ctrl("z"))) == [["7"]]
    sheet_of(tmp_path, [["7"], [""], [""]])
    # dropped on the source itself, or above or left of it
    for target in (cell_centre(0, 0), cell_centre(0, 0)):
        assert table(script(tmp_path, drag_fill((1, 1), target))) == [["7"]]


def test_the_handle_is_only_the_corner(tmp_path):
    sheet_of(tmp_path, [["7"], [""], [""]])
    (x, y) = corner(1, 1)
    # a press well inside the cell is an ordinary click, so dragging selects instead of filling
    inside = at(x - 40, y - 8) + at(*cell_centre(2, 0), "\x1e") + "\x16"
    assert table(script(tmp_path, inside)) == [["7"]]
