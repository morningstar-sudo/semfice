"""Word's page view: the document as A4 sheets."""
import struct
import subprocess

from test_format import build, doc, pdf_of
from test_rich import ribbon  # noqa: F401
from test_ui import ui  # noqa: F401
from test_word import DOWN, EXE, click

PAGES = 31
LINES = "\n".join(f"{i:02}" for i in range(60))
# 1142 pixels between the margins hold 43 lines of 26: line 43 opens page two


def lines_document():
    return build(LINES, [(LINES, 0)])


def marked_line(content):
    return next(line for line in content.split("\n") if "|" in line).replace("|", "")


def picture(tmp_path, content, *options):
    path = tmp_path / "v.adoc"
    path.write_bytes(build(content, [(content, 0)]))
    subprocess.run([EXE, "render", str(path), str(tmp_path / "v.bmp"), *options], check=True)
    data = (tmp_path / "v.bmp").read_bytes()
    offset = struct.unpack_from("<I", data, 10)[0]
    width, height = struct.unpack_from("<ii", data, 18)

    def pixel(x, y):
        row = y if height < 0 else height - 1 - y
        return struct.unpack_from("<I", data, offset + (row * width + x) * 4)[0] & 0xFFFFFF

    return width, abs(height), pixel


def test_the_page_has_a_top_margin(tmp_path):
    first_ink = lambda pixel: min(y for y in range(96, 400) for x in range(0, 300) if pixel(x, y) == 0x1E1E1E)
    _, _, plain = picture(tmp_path, "xin chào")
    _, _, paged = picture(tmp_path, "xin chào", "--pages")
    assert first_ink(paged) - first_ink(plain) == 118
    assert paged(400, 88) == 0xD2D0CE and paged(400, 300) == 0xFFFFFF      # grey above the sheet


def test_clicks_work_in_page_view(tmp_path, ribbon):  # noqa: F811
    base = build("một\nhai\nba", [("một\nhai\nba", 0)])
    # the first line starts 118 pixels further down than in the normal view
    out, _ = doc(tmp_path, ribbon(PAGES) + click(24, 164) + "|", base)
    assert out == "một\n|hai\nba"
    out, _ = doc(tmp_path, ribbon(PAGES) + ribbon(PAGES) + click(24, 46) + "|", base)
    assert out == "một\n|hai\nba"


def test_a_page_break_leaves_a_gap(tmp_path, ribbon):  # noqa: F811
    scroll = click(632, 278)                  # the scrollbar: line 42 at the top
    # a click in the empty band between the pages lands on page one's last line
    paged, _ = doc(tmp_path, ribbon(PAGES) + scroll + click(24, 220) + "|", lines_document())
    assert marked_line(paged) == "42"
    below, _ = doc(tmp_path, ribbon(PAGES) + scroll + click(24, 340) + "|", lines_document())
    assert marked_line(below) == "43"


def test_the_pdf_breaks_where_the_page_view_does(tmp_path):
    reader = pdf_of(tmp_path, [(LINES, 0)])
    assert [page.extract_text().split()[0] for page in reader.pages] == ["00", "43"]
