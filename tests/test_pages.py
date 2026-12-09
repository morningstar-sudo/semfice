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
    _, _, plain = picture(tmp_path, "xin chào", "--flow")
    _, _, paged = picture(tmp_path, "xin chào", "--pages")
    assert first_ink(paged) - first_ink(plain) == 118
    assert paged(400, 300) == 0xFFFFFF
    _, _, window = picture(tmp_path, "xin chào")                           # 75%: the sheet's sides show
    assert window(10, 300) == 0xE6E6E6 and window(400, 300) == 0xFFFFFF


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


PAPER, MARGINS = 72, 73
WORDS = "mot hai ba bon nam sau bay tam " * 40


def setup_of(data):
    return struct.unpack_from("<I", data, len(data) - 4)[0] if data[-8:-4] == b"PAGE" else 0


def saved(tmp_path, keys, start=None):
    path = tmp_path / "p.adoc"
    if start is not None:
        path.write_bytes(start)
    (tmp_path / "k").write_bytes(keys.encode())
    done = subprocess.run([EXE, "--script", str(tmp_path / "k"), str(path)], timeout=30)
    assert done.returncode == 0
    return path.read_bytes()


def test_paper_and_margins_are_saved_with_the_document(tmp_path, ribbon):  # noqa: F811
    plain = build("chữ", [("chữ", 0)])
    assert saved(tmp_path, "", plain) == plain                       # the default adds nothing
    assert setup_of(saved(tmp_path, ribbon(PAPER), plain)) == 1
    assert setup_of(saved(tmp_path, ribbon(MARGINS))) == 3           # kept, and narrow added
    assert setup_of(saved(tmp_path, ribbon(MARGINS))) == 5           # wide
    assert setup_of(saved(tmp_path, ribbon(MARGINS))) == 1           # back to normal
    assert saved(tmp_path, ribbon(PAPER)) == plain


def test_a_damaged_page_setup_is_refused(tmp_path):
    path = tmp_path / "p.adoc"
    for tail in (b"PAGE" + struct.pack("<I", 6), b"PIGE" + struct.pack("<I", 1), b"PAGE"):
        path.write_bytes(build("x", [("x", 0)]) + tail)
        done = subprocess.run([EXE, "read", str(path)], capture_output=True)
        assert done.returncode != 0, tail


def pdf_with(tmp_path, setup):
    import pypdf
    path = tmp_path / "p.adoc"
    path.write_bytes(build(WORDS, [(WORDS, 0)]) + (b"PAGE" + struct.pack("<I", setup) if setup else b""))
    subprocess.run([EXE, "export", str(path), str(tmp_path / "p.pdf")], check=True)
    page = pypdf.PdfReader(str(tmp_path / "p.pdf"), strict=True).pages[0]
    lines = page.extract_text().strip().split("\n")
    return [float(v) for v in page.mediabox], page.get_contents().get_data(), len(lines)


def test_the_pdf_follows_the_page_setup(tmp_path):
    box, content, normal = pdf_with(tmp_path, 0)
    assert box == [0, 0, 595, 842] and b"BT 72.000 " in content
    box, content, _ = pdf_with(tmp_path, 1)
    assert box == [0, 0, 612, 792] and b"BT 72.000 " in content
    _, content, narrow = pdf_with(tmp_path, 2)
    assert b"BT 36.000 " in content and narrow < normal
    _, content, wide = pdf_with(tmp_path, 4)
    assert b"BT 108.000 " in content and wide > normal


def test_the_page_view_follows_the_margins(tmp_path):
    def first_ink(setup):
        path = tmp_path / "v.adoc"
        path.write_bytes(build("chữ", [("chữ", 0)]) + (b"PAGE" + struct.pack("<I", setup) if setup else b""))
        subprocess.run([EXE, "render", str(path), str(tmp_path / "v.bmp"), "--pages"], check=True)
        data = (tmp_path / "v.bmp").read_bytes()
        width = struct.unpack_from("<i", data, 18)[0]
        offset = struct.unpack_from("<I", data, 10)[0]
        return min(y for y in range(96, 500) for x in range(0, 300)
                   if data[offset + (y * width + x) * 4:offset + (y * width + x) * 4 + 3] == b"\x1e\x1e\x1e")
    normal = first_ink(0)
    assert normal - first_ink(2) == 59 and first_ink(4) - normal == 59
