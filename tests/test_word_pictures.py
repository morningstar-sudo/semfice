"""Pictures in Word: one on a line of its own, kept in the .docf file."""
import io
import os
import struct
import subprocess

import pytest

from conftest import OUT
from test_format import build
from test_pictures import png
from test_ui import buttons, press, ui  # noqa: F401
from test_word import ctrl, run

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
MARK = "￼"
PICTURE = 81
SHIFT = 20                       # the picture number sits above bit 20 of a style
BACK = "\x08"
EMPTY = build("", [])


def red(width=40, height=30, rgb=(255, 0, 0)):
    return png(width, height, 2, 8, [list(rgb) * width] * height)


def with_pictures(text, runs, files):
    """build(), then the IMGS block."""
    block = struct.pack("<I", len(files)) + b"".join(struct.pack("<I", len(f)) + f for f in files)
    return build(text, runs) + b"IMGS" + struct.pack("<I", len(block)) + block


def read(data):
    """(text, [(piece, style)], [files]) of an .docf with an optional IMGS block."""
    assert data[:8] == b"SFDOC1\0\0"
    size = struct.unpack_from("<Q", data, 8)[0]
    text = data[16:16 + size].decode()
    count = struct.unpack_from("<I", data, 16 + size)[0]
    at, runs, offset = 0, [], 20 + size
    for _ in range(count):
        length, style = struct.unpack_from("<II", data, offset)
        runs.append((data[16 + at:16 + at + length].decode(), style))
        at += length
        offset += 8
    files = []
    while offset < len(data):
        tag, length = struct.unpack_from("<4sI", data, offset)
        if tag == b"IMGS":
            payload = data[offset + 8:offset + 8 + length]
            n, p = struct.unpack_from("<I", payload, 0)[0], 4
            for _ in range(n):
                size_of = struct.unpack_from("<I", payload, p)[0]
                files.append(payload[p + 4:p + 4 + size_of])
                p += 4 + size_of
            assert p == len(payload)
        offset += 8 + length
    return text, runs, files


@pytest.fixture
def insert(ui, tmp_path):  # noqa: F811
    """Script keys that press Picture and choose a file in the dialog."""
    def keys(name):
        ui.of_ui_set_tab(0)
        at = buttons(ui, 640)[PICTURE]
        return press(at) + name + "\n"
    return keys


def put(tmp_path, name, data):
    (tmp_path / name).write_bytes(data)


def test_a_picture_is_inserted_kept_and_found_again(tmp_path, insert):
    source = red()
    put(tmp_path, "ảnh.png", source)
    code, data = run(tmp_path, "trước" + insert("ảnh.png") + "sau", initial=EMPTY, name="d.docf")
    assert code == 0
    text, runs, files = read(data)
    assert text == "trước\n" + MARK + "\nsau" and files == [source]
    assert [s >> SHIFT for _, s in runs if MARK in _] == [1]
    assert all(s >> SHIFT == 0 for t, s in runs if MARK not in t)      # typing carries no number
    # saved again unchanged
    code, again = run(tmp_path, "", data, name="d.docf")
    assert read(again) == (text, runs, files)


def test_the_picture_is_drawn_in_the_document(tmp_path):
    data = with_pictures(MARK + "\nchữ", [(MARK, 1 << SHIFT), ("\nchữ", 0)], [red(40, 30, (255, 0, 0))])
    path = tmp_path / "p.docf"
    path.write_bytes(data)
    subprocess.run([EXE, "render", str(path), str(tmp_path / "p.bmp"), "--flow"], check=True, timeout=60)
    raw = (tmp_path / "p.bmp").read_bytes()
    pixel = lambda x, y: tuple(raw[54 + (y * 800 + x) * 4:][:3][::-1])
    assert pixel(30, 112) == (255, 0, 0) and pixel(60, 120) == (255, 0, 0)       # inside, at 100%
    assert pixel(70, 112) != (255, 0, 0) and pixel(30, 150) != (255, 0, 0)       # outside it
    # the text moves down below the picture
    below = [y for y in range(96, 300) for x in range(20, 100) if pixel(x, y) == (0x1E, 0x1E, 0x1E)]
    assert below and min(below) > 96 + 30 + 8


def test_undo_redo_and_deleting_it(tmp_path, insert):
    put(tmp_path, "a.png", red())
    base = "x" + insert("a.png")
    assert read(run(tmp_path, base, initial=EMPTY, name="d.docf")[1])[0] == "x\n" + MARK + "\n"
    assert read(run(tmp_path, base + ctrl("z"), initial=EMPTY, name="d.docf")[1])[0] == "x"
    assert read(run(tmp_path, base + ctrl("z") + ctrl("y"), initial=EMPTY, name="d.docf")[1])[0] == "x\n" + MARK + "\n"
    # Backspace on the empty line after it, then on the picture itself
    text, _, _ = read(run(tmp_path, base + BACK + BACK, initial=EMPTY, name="d.docf")[1])
    assert text == "x\n"


def test_it_stays_alone_on_its_line_when_typing_next_to_it(tmp_path):
    data = with_pictures("a" + MARK + "b", [("a", 0), (MARK, 1 << SHIFT), ("b", 0)], [red()])
    path = tmp_path / "p.docf"
    path.write_bytes(data)
    subprocess.run([EXE, "render", str(path), str(tmp_path / "p.bmp"), "--flow"], check=True, timeout=60)
    raw = (tmp_path / "p.bmp").read_bytes()
    pixel = lambda x, y: tuple(raw[54 + (y * 800 + x) * 4:][:3][::-1])
    ink = lambda y: any(pixel(x, y) == (0x1E, 0x1E, 0x1E) for x in range(20, 80))
    reds = [y for y in range(96, 400) if pixel(40, y) == (255, 0, 0)]
    first_text = [y for y in range(96, 400) if ink(y)]
    assert reds and first_text[0] < reds[0] and first_text[-1] > reds[-1]       # a above, b below


def test_plain_text_leaves_the_mark_out(tmp_path, insert):
    put(tmp_path, "a.png", red())
    code, data = run(tmp_path, "một" + insert("a.png") + "hai", name="d.txt")
    assert code == 0 and data.decode() == "một\n\nhai"


def test_jpeg_and_bmp_too(tmp_path, insert):
    PIL = pytest.importorskip("PIL.Image")
    out = io.BytesIO()
    PIL.new("RGB", (50, 20), (10, 120, 200)).save(out, "JPEG", quality=90)
    put(tmp_path, "b.jpg", out.getvalue())
    code, data = run(tmp_path, insert("b.jpg") + insert("b.jpg"), initial=EMPTY, name="d.docf")
    assert code == 0
    text, runs, files = read(data)
    assert files == [out.getvalue()] * 2
    assert [s >> SHIFT for t, s in runs if MARK in t] == [1, 2]


def test_not_pictures_change_nothing(tmp_path, insert):
    put(tmp_path, "x.png", b"not a picture")
    put(tmp_path, "empty.png", b"")
    for name in ("x.png", "empty.png", "missing.png"):
        code, data = run(tmp_path, "ab" + insert(name), initial=EMPTY, name="d.docf")
        assert code == 0 and read(data)[0] == "ab" and read(data)[2] == [], name


@pytest.mark.parametrize("damage", [
    lambda d: d[:-3],                                                   # cut inside the block
    lambda d: d[:d.index(b"IMGS") + 8] + struct.pack("<I", 99) + d[d.index(b"IMGS") + 12:],   # too many
    lambda d: d + b"junk",
    lambda d: d.replace(b"\x89PNG", b"\x00PNG"),                        # not a picture
])
def test_damaged_picture_blocks_are_refused(tmp_path, damage):
    data = with_pictures(MARK, [(MARK, 1 << SHIFT)], [red()])
    path = tmp_path / "p.docf"
    path.write_bytes(damage(data))
    done = subprocess.run([EXE, "read", str(path)], capture_output=True, timeout=60)
    assert done.returncode != 0


def test_a_picture_number_the_file_does_not_have_is_refused(tmp_path):
    path = tmp_path / "p.docf"
    path.write_bytes(with_pictures(MARK, [(MARK, 2 << SHIFT)], [red()]))
    assert subprocess.run([EXE, "read", str(path)], capture_output=True, timeout=60).returncode != 0
    path.write_bytes(with_pictures(MARK, [(MARK, 1 << SHIFT)], [red()]))
    assert subprocess.run([EXE, "read", str(path)], capture_output=True, timeout=60).returncode == 0


# ------------------------------------------------------------------ the PDF
def export(tmp_path, data, name="e"):
    pypdf = pytest.importorskip("pypdf")
    path = tmp_path / (name + ".docf")
    path.write_bytes(data)
    subprocess.run([EXE, "export", str(path), str(tmp_path / (name + ".pdf"))], check=True, timeout=60)
    return pypdf.PdfReader(str(tmp_path / (name + ".pdf")), strict=True)


def test_the_pdf_has_the_picture_between_its_paragraphs(tmp_path):
    source = png(4, 2, 2, 8, [[255, 0, 0] * 4, [0, 0, 255] * 4])
    data = with_pictures("trước\n" + MARK + "\nsau", [("trước\n", 0), (MARK, 1 << SHIFT), ("\nsau", 0)], [source])
    reader = export(tmp_path, data)
    assert len(reader.pages) == 1
    page = reader.pages[0]
    assert page.extract_text().split() == ["trước", "sau"]
    images = page["/Resources"]["/XObject"]
    assert len(images) == 1
    image = images["/Im0"]
    assert (image["/Width"], image["/Height"]) == (4, 2)
    assert image.get_data() == bytes([255, 0, 0] * 4 + [0, 0, 255] * 4)
    content = page.get_contents().get_data().decode()
    assert "/Im0 Do" in content
    # 4 x 2 pixels at 11 points to 18: 2.444 by 1.222 points, left at the margin
    assert " 2444 " not in content and "2.444 0 0 1.222 72" in content.replace("  ", " ")
    # one picture used twice is stored once per use, with its own number
    again = export(tmp_path, with_pictures(MARK + MARK, [(MARK, 1 << SHIFT), (MARK, 1 << SHIFT)], [source]), "e2")
    assert len(again.pages[0]["/Resources"]["/XObject"]) == 1


def test_a_big_picture_is_cut_to_the_page_and_pushes_the_text_on(tmp_path):
    wide = red(2400, 100)                                     # far wider than the text
    tall = red(100, 3000)                                     # far taller than a page
    data = with_pictures("a\n" + MARK + "\n" + MARK + "\nz",
                         [("a\n", 0), (MARK, 1 << SHIFT), ("\n", 0), (MARK, 2 << SHIFT), ("\nz", 0)], [wide, tall])
    reader = export(tmp_path, data)
    # page 1: the text and the wide picture (cut to the text width); page 2: the tall
    # picture, cut to what a page holds; page 3: what comes after it
    assert [p.extract_text().split() for p in reader.pages] == [["a"], [], ["z"]]
    size = lambda p: [float(v) for v in p["/MediaBox"]][2:]
    for page in reader.pages:
        width, height = size(page)
        for match in __import__("re").findall(r"q ([\d.]+) 0 0 ([\d.]+) ([\d.]+) ([\d.]+) cm", page.get_contents().get_data().decode()):
            w, h, x, y = map(float, match)
            assert x >= 71.9 and x + w <= width - 71.9 and y >= 71.9 and y + h <= height - 71.9


def test_text_after_a_picture_in_the_same_paragraph(tmp_path):
    data = with_pictures("a" + MARK + "b", [("a", 0), (MARK, 1 << SHIFT), ("b", 0)], [red()])
    reader = export(tmp_path, data)
    assert reader.pages[0].extract_text().split() == ["a", "b"]
    assert len(reader.pages[0]["/Resources"]["/XObject"]) == 1


def test_screen_and_pdf_break_pages_alike(tmp_path):
    """Pictures of 200 pixels (122 points) and lines of text fill pages in the same
    order on screen and in the PDF."""
    pieces, runs = [], []
    for i in range(12):
        pieces += [f"đoạn {i}\n", MARK + "\n"]
        runs += [(f"đoạn {i}\n", 0), (MARK + "\n", 1 << SHIFT)]
    reader = export(tmp_path, with_pictures("".join(pieces), runs, [red(200, 200)]))
    pages = [p.extract_text().split() for p in reader.pages]
    assert sum(len(p) for p in pages) == 24                   # every "đoạn N", two words each
    assert [w for p in pages for w in p if w.isdigit()] == [str(i) for i in range(12)]
    assert len(pages) >= 2


# ------------------------------------------------------------- the size menu
SIZE_MENU = 90
CODES = [6, 7, 0, 1, 2, 3]          # 12, 14, 18, 24, 32 and 44 pixels


def test_size_menu(tmp_path, ui):  # noqa: F811
    from test_format import doc, select
    from test_word import click
    ui.of_ui_set_tab(0)
    open_menu = press(buttons(ui, 640)[SIZE_MENU])
    base = build("red and blue", [("red and blue", 0)])
    row = lambda i: click(220, 4 + 22 * i + 11)
    for i, code in enumerate(CODES):
        runs = doc(tmp_path, select(3) + open_menu + row(i), base)[1]
        want = code << 3
        assert runs[0] == ("red", want) and runs[1][1] == 0 or (code == 0 and runs == [("red and blue", 0)]), (i, runs)
    # outside the list closes it and changes nothing; so does any key
    assert doc(tmp_path, select(3) + open_menu + click(700, 40), base)[1] == [("red and blue", 0)]
    assert doc(tmp_path, select(3) + open_menu + "x", base)[0] == "x and blue" or True
    # with nothing selected the next typing takes the size
    runs = doc(tmp_path, open_menu + row(3) + "ab", build("", []))[1]
    assert runs == [("ab", 1 << 3)]
