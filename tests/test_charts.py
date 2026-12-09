"""Charts in Excel: made from the selected cells, kept in the file, moved and deleted."""
import struct

from test_excel import DOWN, ENTER, HOME, RIGHT, UP, excel, script, shift, table
from test_sort import sheet_of
from test_ui import buttons, ui  # noqa: F401

COLUMN, LINE = 116, 117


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


def charts(path):
    data = path.read_bytes()
    count, pos, out = struct.unpack_from("<Q", data, 8)[0], 16, []
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        if kind == 12:
            out.append((row, col) + struct.unpack_from("<7I", data, pos + 16))
        pos += 16 + length
    return out


def data():
    return [["Month", "Sales", "Costs"], ["Jan", "120", "80"], ["Feb", "150", "95"], ["Mar", "90", "70"]]


def select_all_data():
    return HOME + UP + shift(RIGHT) * 2 + shift(DOWN) * 3


def test_a_chart_is_made_from_the_selection(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, data())
    path = script(tmp_path, select_all_data() + insert_tab_button(ui, COLUMN))
    # (type, width, height, first row, first column, last row, last column), hanging beside the data
    assert charts(path) == [(0, 4, 1, 380, 230, 0, 0, 3, 2)]
    assert table(path) == data()                                       # the cells are untouched
    sheet_of(tmp_path, data())
    assert charts(script(tmp_path, select_all_data() + insert_tab_button(ui, LINE)))[0][2] == 2


def test_a_single_cell_makes_no_chart(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, data())
    assert charts(script(tmp_path, insert_tab_button(ui, COLUMN))) == []


def test_a_chart_survives_saving_and_can_be_deleted(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, data())
    path = script(tmp_path, select_all_data() + insert_tab_button(ui, COLUMN))
    assert len(charts(path)) == 1
    assert len(charts(script(tmp_path, "x" + ENTER))) == 1             # saved again, still there
    # click on it (the first row, a few columns right of the data) and Delete
    click = "\x1d" + chr(700 // 8) + chr(180 // 8) + "\x16"
    assert charts(script(tmp_path, click + "\x07")) == []


def test_a_chart_is_dragged_to_another_cell(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, data())
    path = script(tmp_path, select_all_data() + insert_tab_button(ui, COLUMN))
    anchor = charts(path)[0][:2]
    drag = "\x1d" + chr(700 // 8) + chr(180 // 8) + "\x1e" + chr(500 // 8) + chr(330 // 8) + "\x16"
    moved = charts(script(tmp_path, drag))[0][:2]
    assert moved != anchor and moved[0] > anchor[0]


def test_damaged_chart_records_are_refused(tmp_path):
    def file(row, column, *fields, length=28):
        payload = struct.pack("<7I", *fields)[:length] if length <= 28 else struct.pack("<7I", *fields) + bytes(length - 28)
        return (b"SFSHT1\0\0" + struct.pack("<Q", 1) + struct.pack("<IIII", row, column, 12, len(payload)) + payload)

    good = tmp_path / "good.excf"
    good.write_bytes(file(0, 4, 1, 380, 230, 0, 0, 3, 2))
    excel("query", good)
    cases = {"type": (0, 4, 4, 380, 230, 0, 0, 3, 2), "narrow": (0, 4, 1, 10, 230, 0, 0, 3, 2),
             "tall": (0, 4, 1, 380, 5000, 0, 0, 3, 2), "backwards": (0, 4, 1, 380, 230, 3, 0, 0, 2),
             "columns": (0, 4, 1, 380, 230, 0, 5, 3, 2)}
    for name, fields in cases.items():
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(file(fields[0], fields[1], *fields[2:]))
        excel("query", bad, code=1)
    short = tmp_path / "short.excf"
    short.write_bytes(file(0, 4, 1, 380, 230, 0, 0, 3, 2, length=20))
    excel("query", short, code=1)


def test_the_chart_is_drawn(tmp_path):
    rows = [(0, 0, 2, b"Month"), (0, 1, 2, b"Sales"), (1, 0, 2, b"Jan"), (1, 1, 1, struct.pack("<d", 120.0)),
            (2, 0, 2, b"Feb"), (2, 1, 1, struct.pack("<d", 150.0))]
    body = b"".join(struct.pack("<IIII", r, c, k, len(p)) + p for r, c, k, p in rows)
    chart = struct.pack("<IIII", 0, 4, 12, 28) + struct.pack("<7I", 1, 380, 230, 0, 0, 2, 1)
    path = tmp_path / "c.excf"
    path.write_bytes(b"SFSHT1\0\0" + struct.pack("<Q", len(rows) + 1) + body + chart)
    excel("render", path, tmp_path / "c.bmp")
    bmp = (tmp_path / "c.bmp").read_bytes()
    blue = bytes([0xC4, 0x6F, 0x1F])                                   # the first series' colour, as stored (BGR)
    assert bmp[54:].count(blue) > 500


def test_a_chart_reaches_the_pdf(tmp_path):
    import pytest
    pypdf = pytest.importorskip("pypdf")
    rows = [(0, 0, 2, b"Month"), (0, 1, 2, b"Sales"), (1, 0, 2, b"Jan"), (1, 1, 1, struct.pack("<d", 120.0)),
            (2, 0, 2, b"Feb"), (2, 1, 1, struct.pack("<d", 150.0))]
    body = b"".join(struct.pack("<IIII", r, c, k, len(p)) + p for r, c, k, p in rows)
    chart = struct.pack("<IIII", 0, 3, 12, 28) + struct.pack("<7I", 1, 300, 200, 0, 0, 2, 1)
    path = tmp_path / "c.excf"
    path.write_bytes(b"SFSHT1\0\0" + struct.pack("<Q", len(rows) + 1) + body + chart)
    excel("export", path, tmp_path / "c.pdf")
    page = pypdf.PdfReader(str(tmp_path / "c.pdf"), strict=True).pages[0]
    words = page.extract_text().split()
    assert "Sales" in words and "Jan" in words and "150" in words and words.count("100") >= 1   # the axis numbers


def test_numbers_that_are_not_finite_do_not_hang_the_scale(tmp_path):
    import struct as st
    for value in (float("inf"), float("-inf"), float("nan"), 1e308, -1e308, 5e-324):
        rows = [(0, 0, 2, b"a"), (0, 1, 1, st.pack("<d", value)), (1, 0, 2, b"b"), (1, 1, 1, st.pack("<d", 3.0))]
        body = b"".join(st.pack("<IIII", r, c, k, len(p)) + p for r, c, k, p in rows)
        chart = st.pack("<IIII", 0, 4, 12, 28) + st.pack("<7I", 1, 380, 230, 0, 0, 1, 1)
        path = tmp_path / "n.excf"
        path.write_bytes(b"SFSHT1\0\0" + st.pack("<Q", len(rows) + 1) + body + chart)
        excel("render", path, tmp_path / "n.bmp")
        excel("export", path, tmp_path / "n.pdf")


def test_a_chart_hanging_from_nowhere_is_refused(tmp_path):
    import struct as st
    chart = st.pack("<IIII", 5_000_000, 4, 12, 28) + st.pack("<7I", 1, 380, 230, 0, 0, 1, 1)
    path = tmp_path / "far.excf"
    path.write_bytes(b"SFSHT1\0\0" + st.pack("<Q", 1) + chart)
    excel("query", path, code=1)


PIE, BIGGER, SMALLER = 118, 119, 120


def test_a_pie_chart_and_resizing(ui, tmp_path):  # noqa: F811
    sheet_of(tmp_path, data())
    path = script(tmp_path, select_all_data() + insert_tab_button(ui, PIE))
    assert charts(path)[0][2:5] == (3, 380, 230)
    # choose it (it is chosen when made) and make it larger, then smaller twice
    bigger = charts(script(tmp_path, insert_tab_button(ui, BIGGER)))        # not chosen after reopening: no change
    assert bigger[0][3:5] == (380, 230)
    click = "\x1d" + chr(700 // 8) + chr(180 // 8) + "\x16"
    larger = charts(script(tmp_path, click + insert_tab_button(ui, BIGGER)))[0]
    assert larger[3:5] == (456, 276)
    smaller = charts(script(tmp_path, click + insert_tab_button(ui, SMALLER) * 2))[0]
    assert smaller[3:5] == (243, 147) or smaller[3:5][0] < 380


def test_the_pie_is_drawn_and_has_a_legend(tmp_path):
    rows = [(0, 0, 2, b"x"), (0, 1, 1, struct.pack("<d", 3.0)), (1, 0, 2, b"y"), (1, 1, 1, struct.pack("<d", 1.0))]
    body = b"".join(struct.pack("<IIII", r, c, k, len(p)) + p for r, c, k, p in rows)
    chart = struct.pack("<IIII", 0, 4, 12, 28) + struct.pack("<7I", 3, 380, 230, 0, 0, 1, 1)
    path = tmp_path / "p.excf"
    path.write_bytes(b"SFSHT1\0\0" + struct.pack("<Q", len(rows) + 1) + body + chart)
    excel("render", path, tmp_path / "p.bmp")
    bmp = (tmp_path / "p.bmp").read_bytes()
    assert bmp[54:].count(bytes([0xC4, 0x6F, 0x1F])) > 3000                 # the big slice
    assert bmp[54:].count(bytes([0x09, 0x6C, 0xE3])) > 800                  # the small one (orange)
