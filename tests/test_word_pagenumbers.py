"""Page numbers at the foot of each page: in the PDF, in page view, and kept in the file."""
import os
import subprocess

import pytest

from conftest import OUT
from test_format import build
from test_ui import buttons, press, ui  # noqa: F401
from test_word import run

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
PAGENUM = 124
TAB_VIEW = 2


def view_button(ui, command):  # noqa: F811
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    tabs = buttons(ui, 640)
    ui.of_ui_set_tab(TAB_VIEW)
    point = buttons(ui, 640)[command]
    ui.of_ui_set_tab(0)
    return press(tabs[0x100 + TAB_VIEW]) + press(point)


def body():
    return "".join(f"line number {i} of a long document\n" for i in range(150))


def test_a_button_turns_numbers_on_and_the_file_keeps_it(ui, tmp_path):  # noqa: F811
    code, data = run(tmp_path, view_button(ui, PAGENUM) + "x", name="n.docf")
    assert code == 0
    assert b"PGNO" in data
    code, data = run(tmp_path, view_button(ui, PAGENUM), name="n.docf")   # a second press
    assert b"PGNO" not in data


def test_the_pdf_has_a_number_on_every_page(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    text = body()
    plain = tmp_path / "p.docf"
    plain.write_bytes(build(text, [(text, 0)]))
    numbered = tmp_path / "n.docf"
    numbered.write_bytes(build(text, [(text, 0)]) + b"PGNO" + (1).to_bytes(4, "little"))
    pages = {}
    for name, path in (("plain", plain), ("numbered", numbered)):
        subprocess.run([EXE, "export", str(path), str(tmp_path / (name + ".pdf"))], check=True, timeout=60)
        pages[name] = pypdf.PdfReader(str(tmp_path / (name + ".pdf")), strict=True).pages
    assert len(pages["plain"]) == len(pages["numbered"]) >= 3
    for index, page in enumerate(pages["numbered"], 1):
        words = page.extract_text().split()
        assert words[-1] == str(index), (index, words[-5:])           # the number is the last thing on it
    assert pages["plain"][0].extract_text().split()[-1] != "1"


def test_a_damaged_page_number_block_is_refused(tmp_path):
    text = "hello\n"
    path = tmp_path / "b.docf"
    path.write_bytes(build(text, [(text, 0)]) + b"PGNO" + (2).to_bytes(4, "little"))
    assert subprocess.run([EXE, "read", str(path)], capture_output=True, timeout=30).returncode != 0
    path.write_bytes(build(text, [(text, 0)]) + b"PGNO" + (1).to_bytes(4, "little"))
    assert subprocess.run([EXE, "read", str(path)], capture_output=True, timeout=30).returncode == 0


# ------------------------------------------------------- the text over and under the pages
HEADER, FOOTER = 125, 126


def block(tag, text):
    raw = text.encode()
    return tag + len(raw).to_bytes(4, "little") + raw


def test_the_header_is_typed_in_the_bar_and_kept(ui, tmp_path):  # noqa: F811
    keys = view_button(ui, HEADER) + "Quarterly report" + "\n" + view_button(ui, FOOTER) + "Draft" + "\n"
    code, data = run(tmp_path, keys + "x", name="h.docf")
    assert code == 0
    assert block(b"HEAD", "Quarterly report") in data and block(b"FOOT", "Draft") in data
    assert data.index(b"HEAD") < data.index(b"FOOT")
    # the bar edits what is there, and Backspace takes letters away
    code, data = run(tmp_path, view_button(ui, HEADER) + "\x08\x08\x08\n", name="h.docf")
    assert block(b"HEAD", "Quarterly rep") in data
    # empty again: no block
    code, data = run(tmp_path, view_button(ui, HEADER) + "\x08" * 20 + "\n", name="h.docf")
    assert b"HEAD" not in data and b"FOOT" in data


def test_the_pdf_has_the_head_and_the_foot_on_every_page(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    text = body()
    path = tmp_path / "hf.docf"
    path.write_bytes(build(text, [(text, 0)]) + b"PGNO" + (1).to_bytes(4, "little")
                     + block(b"HEAD", "Annual report") + block(b"FOOT", "Confidential"))
    subprocess.run([EXE, "export", str(path), str(tmp_path / "hf.pdf")], check=True, timeout=60)
    pages = pypdf.PdfReader(str(tmp_path / "hf.pdf"), strict=True).pages
    assert len(pages) >= 3
    for index, page in enumerate(pages, 1):
        words = page.extract_text().split()
        assert words[:2] == ["Annual", "report"], (index, words[:4])
        assert words[-2:] == ["Confidential", str(index)], (index, words[-4:])


def test_vietnamese_marks_and_damaged_blocks(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    text = "xin chào\n"
    path = tmp_path / "v.docf"
    path.write_bytes(build(text, [(text, 0)]) + block(b"HEAD", "Báo cáo tháng"))
    subprocess.run([EXE, "export", str(path), str(tmp_path / "v.pdf")], check=True, timeout=60)
    assert pypdf.PdfReader(str(tmp_path / "v.pdf"), strict=True).pages[0].extract_text().split()[:3] == ["Báo", "cáo", "tháng"]
    for name, tail in (("empty", b"HEAD" + (0).to_bytes(4, "little")),
                       ("long", b"HEAD" + (201).to_bytes(4, "little") + b"x" * 201),
                       ("cut", b"HEAD" + (9).to_bytes(4, "little") + b"abc"),
                       ("utf8", b"FOOT" + (2).to_bytes(4, "little") + b"\xff\xfe")):
        bad = tmp_path / (name + ".docf")
        bad.write_bytes(build(text, [(text, 0)]) + tail)
        assert subprocess.run([EXE, "read", str(bad)], capture_output=True, timeout=30).returncode != 0, name
