"""Word: Noto Sans or Noto Serif."""
import struct
import subprocess

import pytest

from test_format import build, doc, pdf_of
from test_ui import TAB, buttons, press, ui  # noqa: F401
from test_word import EXE, RIGHT, ctrl, shift

SERIF_BUTTON, SERIF = 63, 1 << 18
BOLD, ITALIC = 1, 2


@pytest.fixture
def serif(ui):  # noqa: F811
    ui.of_ui_set_tab(0)
    return press(buttons(ui, 800)[SERIF_BUTTON])


def test_toggling_serif_on_a_selection_and_while_typing(tmp_path, serif):
    base = build("chữ có chân", [("chữ có chân", 0)])
    keys = shift(RIGHT) * 3 + serif
    assert doc(tmp_path, keys, base)[1] == [("chữ", SERIF), (" có chân", 0)]
    assert doc(tmp_path, keys + serif, base)[1] == [("chữ có chân", 0)]
    assert doc(tmp_path, keys + ctrl("z"), base)[1] == [("chữ có chân", 0)]
    (tmp_path / "d.docf").unlink()
    assert doc(tmp_path, serif + "serif" + serif + " sans") == ("serif sans", [("serif", SERIF), (" sans", 0)])


def render(tmp_path, style):
    path = tmp_path / "f.docf"
    text = "Hamburgefonstiv Việt ngữ"
    path.write_bytes(build(text, [(text, style)]))
    subprocess.run([EXE, "render", str(path), str(tmp_path / "f.bmp")], check=True)
    return (tmp_path / "f.bmp").read_bytes()


def test_every_face_looks_different_on_screen(tmp_path):
    pictures = [render(tmp_path, family | face) for family in (0, SERIF)
                for face in (0, BOLD, ITALIC, BOLD | ITALIC)]
    assert len(set(pictures)) == 8


def test_the_pdf_embeds_the_serif_faces(tmp_path):
    reader = pdf_of(tmp_path, [("sans\n", 0), ("chân\n", SERIF), ("đậm chân\n", SERIF | BOLD),
                               ("nghiêng chân\n", SERIF | ITALIC), ("cả hai", SERIF | BOLD | ITALIC)])
    page = reader.pages[0]
    names = sorted(f.get_object()["/BaseFont"].split("+")[1] for f in page["/Resources"]["/Font"].values())
    assert names == ["NotoSans", "NotoSerif", "NotoSerif-Bold", "NotoSerif-BoldItalic", "NotoSerif-Italic"]
    assert page.extract_text().split() == "sans chân đậm chân nghiêng chân cả hai".split()
    assert len((tmp_path / "f.pdf").read_bytes()) < 400_000                    # still subsets
