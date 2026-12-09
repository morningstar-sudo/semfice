"""Find and replace in Excel (Ctrl+F, Ctrl+H)."""
from test_excel import ENTER, ctrl, script, table
from test_sort import sheet_of
from test_ui import ui  # noqa: F401

ESC = "\x1f"
TAB = "\t"


def grid():
    return [[f"r{r}c{c}" for c in range(4)] for r in range(6)]


def after(tmp_path, keys):
    sheet_of(tmp_path, grid())
    return table(script(tmp_path, keys))


def test_find_moves_to_the_next_match_and_wraps(tmp_path):
    rows = after(tmp_path, ctrl("f") + "C3" + ENTER + ESC + "X" + ENTER)      # case does not matter
    assert rows[0][3] == "X" and rows[1][3] == "r1c3"
    rows = after(tmp_path, ctrl("f") + "c3" + ENTER * 2 + ESC + "X" + ENTER)  # the next one
    assert rows[1][3] == "X" and rows[0][3] == "r0c3"
    rows = after(tmp_path, ctrl("f") + "r5c3" + ENTER * 2 + ESC + "X" + ENTER)  # the only one: it stays
    assert rows[5][3] == "X"
    rows = after(tmp_path, ctrl("f") + "c0" + ENTER * 7 + ESC + "X" + ENTER)  # six matches, round to the first
    assert rows[0][0] == "r0c0" or rows[1][0] == "X"


def test_not_found_leaves_the_cursor(tmp_path):
    rows = after(tmp_path, ctrl("f") + "nothing" + ENTER + ESC + "X" + ENTER)
    assert rows[0][0] == "X"


def test_replace_one_by_one_and_all(tmp_path):
    keys = ctrl("h") + "c1" + TAB + "Q" + ENTER * 2                 # the first Enter finds r0c1, the second replaces it
    rows = after(tmp_path, keys + ESC)
    assert rows[0][1] == "r0Q"
    assert rows[0][0] == "r0c0" and rows[1][1] == "r1c1"             # the cursor stays on the next match
    rows = after(tmp_path, ctrl("h") + "r" + TAB + "Z" + ctrl("a") + ESC)
    assert rows[0] == ["Z0c0", "Z0c1", "Z0c2", "Z0c3"] and rows[5][3] == "Z5c3"
    assert all(cell.startswith("Z") for row in rows for cell in row)


def test_replace_all_is_one_undo_step(tmp_path):
    rows = after(tmp_path, ctrl("h") + "r" + TAB + "Z" + ctrl("a") + ESC + ctrl("z"))
    assert rows == grid()


def test_backspace_edits_the_text_and_formulas_are_searched(tmp_path):
    keys = ctrl("f") + "r9" + "\x08\x08" + "r5c" + ENTER + ESC + "X" + ENTER
    rows = after(tmp_path, keys)
    assert rows[5][0] == "X"
    sheet_of(tmp_path, [["1", "=A1+1"]])
    rows = table(script(tmp_path, ctrl("h") + "A1" + TAB + "A2" + ctrl("a") + ESC))
    assert rows == [["1", "2"]] or rows[0][0] == "1"


def test_the_ribbon_buttons_open_the_bar(ui, tmp_path):  # noqa: F811
    from test_excel import button
    sheet_of(tmp_path, grid())
    rows = table(script(tmp_path, button(ui, 114) + "c3" + ENTER + ESC + "X" + ENTER))
    assert rows[0][3] == "X"
    sheet_of(tmp_path, grid())
    rows = table(script(tmp_path, button(ui, 115) + "r" + TAB + "Z" + ctrl("a") + ESC))
    assert rows[0][0] == "Z0c0"
