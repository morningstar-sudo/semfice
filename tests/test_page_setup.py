"""Portrait or landscape pages for the PDF of a sheet."""
import struct

import pytest

from test_excel import ENTER, excel, script
from test_ui import buttons, ui  # noqa: F401

ORIENT = 121


def view_button(ui, command):  # noqa: F811
    ui.of_ui_set_profile(2)
    ui.of_ui_set_tab(0)
    tabs = buttons(ui, 960)
    ui.of_ui_set_tab(2)
    x, y = buttons(ui, 960)[command]
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    press = lambda p: "\x1d" + chr((p[0] + 4) // 8) + chr((p[1] + 4) // 8) + "\x16"
    return press(tabs[0x102]) + press((x, y))


def kinds(path):
    data = path.read_bytes()
    count, pos, out = struct.unpack_from("<Q", data, 8)[0], 16, []
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        out.append((kind, row))
        pos += 16 + length
    return out


def test_the_button_toggles_and_the_file_keeps_it(ui, tmp_path):  # noqa: F811
    press = view_button(ui, ORIENT)
    path = script(tmp_path, "x" + ENTER + press)
    assert (13, 1) in kinds(path)
    path = script(tmp_path, "y" + ENTER)                           # saved again: still portrait
    assert (13, 1) in kinds(path)
    path = script(tmp_path, press)                                 # and back to landscape: nothing written
    assert all(kind != 13 for kind, _ in kinds(path))


def test_the_pdf_follows_the_page_setup(ui, tmp_path):  # noqa: F811
    pypdf = pytest.importorskip("pypdf")
    press = view_button(ui, ORIENT)
    path = script(tmp_path, "x" + ENTER + press)
    excel("export", path, tmp_path / "p.pdf")
    page = pypdf.PdfReader(str(tmp_path / "p.pdf"), strict=True).pages[0]
    assert [float(v) for v in page.mediabox] == [0, 0, 595, 842]
    path = script(tmp_path, press)
    excel("export", path, tmp_path / "l.pdf")
    page = pypdf.PdfReader(str(tmp_path / "l.pdf"), strict=True).pages[0]
    assert [float(v) for v in page.mediabox] == [0, 0, 842, 595]


def test_damaged_page_setup_is_refused(tmp_path):
    def file(row, payload=b""):
        return b"SFSHT1\0\0" + struct.pack("<Q", 1) + struct.pack("<IIII", row, 0, 13, len(payload)) + payload
    good = tmp_path / "g.excf"
    good.write_bytes(file(1))
    excel("query", good)
    for name, data in (("two", file(2)), ("payload", file(1, b"x"))):
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(data)
        excel("query", bad, code=1)
