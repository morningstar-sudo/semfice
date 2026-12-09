"""Clicking a column letter or a row number selects the whole column or row."""
from test_excel import DEL, script, table
from test_sort import sheet_of

HEADER_Y = 118                   # the letters sit above the first row (130)
ROW_X = 30                       # the numbers sit left of column A (64)


def click(x, y):
    return "\x1d" + chr(x // 8) + chr(y // 8) + "\x16"


def drag(x0, y0, x1, y1):
    return "\x1d" + chr(x0 // 8) + chr(y0 // 8) + "\x1e" + chr(x1 // 8) + chr(y1 // 8) + "\x16"


def grid():
    return [[f"r{r}c{c}" for c in range(4)] for r in range(40)]


def test_column_b_is_emptied_from_top_to_bottom(tmp_path):
    sheet_of(tmp_path, grid())
    rows = table(script(tmp_path, click(200, HEADER_Y) + DEL))
    assert len(rows) == 40
    assert all(row[1] == "" and row[0] == f"r{i}c0" and row[2] == f"r{i}c2" for i, row in enumerate(rows))


def test_a_row_number_selects_the_whole_row(tmp_path):
    sheet_of(tmp_path, grid())
    rows = table(script(tmp_path, click(ROW_X, 130 + 22 + 8) + DEL))        # row 2
    assert rows[1] == []
    assert rows[0] == ["r0c0", "r0c1", "r0c2", "r0c3"] and rows[2][0] == "r2c0"


def test_the_corner_selects_everything(tmp_path):
    sheet_of(tmp_path, grid())
    assert table(script(tmp_path, click(30, HEADER_Y) + DEL)) == []


def test_dragging_over_letters_selects_several_columns(tmp_path):
    sheet_of(tmp_path, grid())
    rows = table(script(tmp_path, drag(200, HEADER_Y, 300, HEADER_Y) + DEL))     # columns B and C
    assert all(row[0] == f"r{i}c0" and row[1] == "" and row[2] == "" and row[3] == f"r{i}c3"
               for i, row in enumerate(rows))
