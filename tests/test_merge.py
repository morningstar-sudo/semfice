"""Merged cells in Excel: one cell as large as a range, saved in the file."""
import struct

from test_excel import DOWN, ENTER, HOME, RIGHT, UP, button, excel, script, shift, table
from test_freeze import cell_of, records, type_at
from test_sort import at, sheet_of
from test_ui import ui  # noqa: F401

MERGE = 92


def grid(rows=10, columns=6):
    return [[f"r{r}c{c}" for c in range(columns)] for r in range(rows)]


def merge_file(tmp_path, *ranges, name="m.excf"):
    body, count = b"", 0
    for r in range(6):
        for c in range(6):
            text = f"r{r}c{c}".encode()
            body += struct.pack("<IIII", r, c, 2, len(text)) + text
            count += 1
    for r1, c1, r2, c2 in ranges:
        body += struct.pack("<IIII", r1, c1, 10, 8) + struct.pack("<II", r2, c2)
        count += 1
    path = tmp_path / name
    path.write_bytes(b"SFSHT1\0\0" + struct.pack("<Q", count) + body)
    return path


def merges(path):
    data = path.read_bytes()
    count, pos, out = struct.unpack_from("<Q", data, 8)[0], 16, []
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        if kind == 10:
            out.append((row, col) + struct.unpack_from("<II", data, pos + 16))
        pos += 16 + length
    return out


def test_merge_button_joins_the_selection_and_a_second_press_splits(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, grid())
    keys = HOME + UP + DOWN + RIGHT + shift(RIGHT) + shift(DOWN)         # B2:C3
    assert merges(script(tmp_path, keys + button(ui, MERGE))) == [(1, 1, 2, 2)]
    # opened again the cursor is on A1: move into the range, and one press splits it
    inside = DOWN + RIGHT + RIGHT + DOWN
    assert merges(script(tmp_path, inside + button(ui, MERGE))) == []


def test_a_merge_survives_save_and_the_data_stays(tmp_path):
    path = merge_file(tmp_path, (1, 1, 3, 2))
    assert merges(path) == [(1, 1, 3, 2)]
    out = script_on(tmp_path, path, "")
    assert merges(out) == [(1, 1, 3, 2)]
    assert table(out)[2][2] == "r2c2"                                    # hidden cells keep their text


def script_on(tmp_path, path, keys):
    return script(tmp_path, keys, name=path.name)


def test_overlapping_merges_replace_each_other(tmp_path):
    path = merge_file(tmp_path, (0, 0, 1, 1), (1, 1, 2, 2))
    assert merges(script_on(tmp_path, path, "")) == [(1, 1, 2, 2)]


def test_damaged_merge_records_are_refused(tmp_path):
    def file(row, column, payload):
        return b"SFSHT1\0\0" + struct.pack("<Q", 1) + struct.pack("<IIII", row, column, 10, len(payload)) + payload

    good = tmp_path / "good.excf"
    good.write_bytes(file(0, 0, struct.pack("<II", 1, 1)))
    excel("query", good)
    cases = {"backwards": file(3, 3, struct.pack("<II", 1, 1)),
             "one_cell": file(2, 2, struct.pack("<II", 2, 2)),
             "short": file(0, 0, struct.pack("<I", 1)),
             "long": file(0, 0, bytes(12))}
    for name, data in cases.items():
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(data)
        excel("query", bad, code=1)


def test_clicking_a_hidden_cell_picks_the_first_cell(tmp_path):
    path = merge_file(tmp_path, (1, 1, 2, 2))
    # row 3 (index 2) at y 174..196, column C (index 2) at x 256..352: inside the range
    out = script_on(tmp_path, path, type_at(300, 185, "X"))
    assert table(out)[1][1] == "X"                                       # landed in B2
    assert table(out)[2][2] == "r2c2"
