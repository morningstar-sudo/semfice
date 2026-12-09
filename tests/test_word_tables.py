"""Tables in Word: a paragraph with tabs is a row, drawn as cells of a fixed width."""
import subprocess

from conftest import OUT
from test_ui import buttons, press, ui  # noqa: F401
from test_word import ctrl, run

import os

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
TABLE = 109
TAB = "\t"
ENTER = "\n"


def insert_table(ui):  # noqa: F811
    return press(buttons(ui, 640)[TABLE])


def doc(tmp_path, keys, initial=None):
    (tmp_path / "t.docf").unlink(missing_ok=True)
    code, data = run(tmp_path, keys, initial, name="t.docf")
    assert code == 0
    return data


def words(data):
    size = int.from_bytes(data[8:16], "little")
    return data[16:16 + size].decode()


def test_insert_table_makes_three_rows_of_three_cells(ui, tmp_path):  # noqa: F811
    assert words(doc(tmp_path, insert_table(ui))) == "\t\t\n\t\t\n\t\t\n"


def test_tab_moves_between_cells_and_the_last_one_adds_a_row(ui, tmp_path):  # noqa: F811
    keys = insert_table(ui) + "a" + TAB + "b" + TAB + "c" + TAB + "d"
    assert words(doc(tmp_path, keys)) == "a\tb\tc\nd\t\t\n\t\t\n"


def test_enter_in_a_row_adds_a_row_and_on_an_empty_one_leaves(ui, tmp_path):  # noqa: F811
    keys = insert_table(ui) + "x" + ENTER + "y"
    assert words(doc(tmp_path, keys)) == "x\t\t\ny\t\t\n\t\t\n\t\t\n"
    keys = insert_table(ui) + TAB * 8 + ENTER           # empty last row: back to a plain paragraph
    assert words(doc(tmp_path, keys)) == "\t\t\n\t\t\n\n"


def test_a_table_is_drawn_with_borders(ui, tmp_path):  # noqa: F811
    path = tmp_path / "t.docf"
    code, data = run(tmp_path, insert_table(ui) + "a" + TAB + "b", name="t.docf")
    out = tmp_path / "o.bmp"
    subprocess.run([EXE, "render", str(path), str(out)], check=True, timeout=30)
    bmp = out.read_bytes()
    assert bmp[:2] == b"BM"
    # the grey of the borders (8A8A8A) is on the page far more than on a page of plain text
    grey = bytes([0x8A, 0x8A, 0x8A])
    plain = tmp_path / "p.txt"
    plain.write_bytes(b"a\nb\n")
    subprocess.run([EXE, "render", str(plain), str(tmp_path / "p.bmp")], check=True, timeout=30)
    assert bmp[54:].count(grey) > 100 + (tmp_path / "p.bmp").read_bytes()[54:].count(grey)


def test_a_table_reaches_the_pdf(tmp_path):
    import pytest
    pypdf = pytest.importorskip("pypdf")
    source = tmp_path / "t.docf"
    from test_format import build
    body = "one\ttwo\tthree\nfour\tfive\tsix\n"
    source.write_bytes(build(body, [(body, 0)]))
    subprocess.run([EXE, "export", str(source), str(tmp_path / "t.pdf")], check=True, timeout=30)
    text = pypdf.PdfReader(str(tmp_path / "t.pdf"), strict=True).pages[0].extract_text().split()
    assert text == ["one", "two", "three", "four", "five", "six"]


def test_markdown_shows_rows_as_a_table(tmp_path):
    from test_format import build
    body = "Head\n\nA\tB\n1\t2\n\nend\n"
    source = tmp_path / "m.docf"
    source.write_bytes(build(body, [(body, 0)]))
    done = subprocess.run([EXE, "read", str(source), "--markdown"], capture_output=True, timeout=30)
    assert done.returncode == 0
    assert done.stdout.decode().replace("\r\n", "\n") == "Head\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\nend\n"
    body = "\t\n"                                               # a table of empty cells
    source.write_bytes(build(body, [(body, 0)]))
    done = subprocess.run([EXE, "read", str(source), "--markdown"], capture_output=True, timeout=30)
    assert done.returncode == 0 and done.stdout.decode().startswith("|")
