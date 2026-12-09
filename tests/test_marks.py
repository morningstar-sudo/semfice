"""Page breaks, highlighting and the shading of search matches in Word."""
import json
import os
import struct
import subprocess

import pytest

from conftest import OUT
from test_format import build, doc, select
from test_ui import press, ui  # noqa: F401
from test_word import ctrl

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
ST_MARK = 0x80000
BREAK = "\x1b\n"                    # Ctrl+Enter
FF = "\x0c"
BACK = "\x08"


def export(tmp_path, data):
    pypdf = pytest.importorskip("pypdf")
    path = tmp_path / "e.adoc"
    path.write_bytes(data)
    subprocess.run([EXE, "export", str(path), str(tmp_path / "e.pdf")], check=True, timeout=60)
    return pypdf.PdfReader(str(tmp_path / "e.pdf"), strict=True).pages


def plain(text):
    return build(text, [(text, 0)])


def test_ctrl_enter_inserts_a_page_break(tmp_path):
    words, _ = doc(tmp_path, "một" + BREAK + "hai", plain(""))
    assert words == "một\n" + FF + "hai"
    # Backspace after it takes the break away again
    words, _ = doc(tmp_path, "một" + BREAK + BACK + "hai", plain(""))
    assert words == "một\nhai"
    # a paragraph made after it does not start another page
    words, _ = doc(tmp_path, "a" + BREAK + "b\nc", plain(""))
    assert words == "a\n" + FF + "b\nc"


def test_the_pdf_breaks_there(tmp_path):
    pages = export(tmp_path, plain("trang một\n" + FF + "trang hai\nvẫn hai\n" + FF + "trang ba"))
    assert [p.extract_text().split() for p in pages] == [
        ["trang", "một"], ["trang", "hai", "vẫn", "hai"], ["trang", "ba"]]
    assert len(export(tmp_path, plain(FF + "đầu tài liệu"))) == 1      # no blank first page


def picture(tmp_path, data, *options):
    path = tmp_path / "p.adoc"
    path.write_bytes(data)
    subprocess.run([EXE, "render", str(path), str(tmp_path / "p.bmp"), *options], check=True, timeout=60)
    raw = (tmp_path / "p.bmp").read_bytes()
    return struct.unpack("<%dI" % (800 * 600), raw[54:])


def inked_rows(pixels):
    return sorted({y for y in range(100, 576) for x in range(100, 400) if pixels[y * 800 + x] & 0xFFFFFF == 0x1E1E1E})


def test_the_page_view_shows_the_break(tmp_path):
    together = inked_rows(picture(tmp_path, plain("aaaa\nbbbb")))
    apart = inked_rows(picture(tmp_path, plain("aaaa\n" + FF + "bbbb")))
    assert together and max(together) - min(together) < 40
    # the second paragraph has left the first screenful for page two
    assert apart and max(apart) - min(apart) < 15
    # the flow view has no pages, and the form feed takes no room
    assert picture(tmp_path, plain("a\n" + FF + "b"), "--flow") == picture(tmp_path, plain("a\nb"), "--flow")


def test_highlight_button_marks_the_selection(tmp_path, ui):  # noqa: F811
    from test_ui import buttons
    ui.of_ui_set_tab(0)
    mark = press(buttons(ui, 640)[77])
    base = plain("chữ cần nhớ")
    assert doc(tmp_path, select(3) + mark, base)[1] == [("chữ", ST_MARK), (" cần nhớ", 0)]
    assert doc(tmp_path, select(3) + mark + mark, base)[1] == [("chữ cần nhớ", 0)]


def yellowish(value):
    r, g, b = value >> 16 & 255, value >> 8 & 255, value & 255
    return r > 240 and g > 200 and b < 180


def test_highlight_is_drawn_and_exported(tmp_path):
    marked = build("abc def", [("abc", ST_MARK), (" def", 0)])
    assert any(map(yellowish, picture(tmp_path, marked)))
    assert not any(map(yellowish, picture(tmp_path, plain("abc def"))))
    content = lambda data: export(tmp_path, data)[0].get_contents().get_data()
    assert b"1 0.93 0.35 rg" in content(marked) and b"1 0.93 0.35 rg" not in content(plain("abc def"))
    assert export(tmp_path, marked)[0].extract_text().split() == ["abc", "def"]
    out = subprocess.run([EXE, "read", str(tmp_path / "e.adoc"), "--json"], capture_output=True, check=True).stdout
    assert [r for r in json.dumps(json.loads(out)).split("{") if '"highlight": true' in r]


def shaded(value):
    r, g, b = value >> 16 & 255, value >> 8 & 255, value & 255
    return r == 255 and 190 < g < 225 and 130 < b < 180


def area(pixels):
    return sum(1 for v in pixels[96 * 800:576 * 800] if shaded(v))


def test_every_match_is_shaded_while_searching(tmp_path):
    # every box of one word is painted alike, so the area counts the boxes
    one = area(picture(tmp_path, plain(". kho"), "--find", "kho"))    # the caret is not on it
    assert one > 50
    data = plain(". kho báu, cái kho và kho\nnữa: kho\nkhông có gì")
    assert area(picture(tmp_path, data, "--find", "kho")) == 4 * one
    assert area(picture(tmp_path, data, "--find", "KHO")) == 4 * one      # case is ignored
    assert area(picture(tmp_path, data, "--find", "xyz")) == 0
    assert area(picture(tmp_path, data)) == 0
    # a long paragraph that wraps: matches on every line of it
    one = area(picture(tmp_path, plain(". tìm"), "--find", "tìm"))
    assert area(picture(tmp_path, plain(". " + "tìm đi " * 40), "--find", "tìm")) == 40 * one


def test_no_empty_line_above_the_text_after_a_break(tmp_path):
    assert inked_rows(picture(tmp_path, plain(chr(12) + "bbbb"))) == inked_rows(picture(tmp_path, plain("bbbb")))
