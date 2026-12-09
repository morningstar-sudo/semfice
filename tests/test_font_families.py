"""A document font family for Excel and Slides: stepped through with one button,
kept in the file, used on screen and in the PDF."""
import os
import shutil
import struct
import subprocess

import pytest

from conftest import OUT
from test_excel import ENTER, script
from test_freeze import records
from test_ui import buttons, ui  # noqa: F401

FONTS = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts")
NEXT_FONT = 113


@pytest.fixture
def folder(tmp_path):
    here = tmp_path / "fonts"
    here.mkdir()
    for name in ("NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf"):
        shutil.copy(os.path.join(FONTS, name), here / name)
    return here


def program(name):
    return os.path.join(OUT, name + (".exe" if os.name == "nt" else ""))


def view_next_font(ui):  # noqa: F811
    """Excel: the View tab (the third), then the Next font button."""
    ui.of_ui_set_profile(2)
    ui.of_ui_set_tab(0)
    tabs = buttons(ui, 960)
    ui.of_ui_set_tab(2)
    x, y = buttons(ui, 960)[NEXT_FONT]
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    press = lambda p: "\x1d" + chr((p[0] + 4) // 8) + chr((p[1] + 4) // 8) + "\x16"
    return press(tabs[0x102]) + press((x, y))


def pick(row):
    """A click on a row of the list of families (row 0 is the built-in one)."""
    return bs_press(300, 80 + 4 + 22 * row + 11)


def bs_press(x, y):
    return "" + chr(x // 8) + chr(y // 8) + ""


def font_record(path):
    data = path.read_bytes()
    count, pos = struct.unpack_from("<Q", data, 8)[0], 16
    for _ in range(count):
        row, col, kind, length = struct.unpack_from("<IIII", data, pos)
        if kind == 11:
            return data[pos + 16:pos + 16 + length].decode()
        pos += 16 + length
    return None


def run_excel(tmp_path, keys, folder, name="f.excf"):
    path = tmp_path / name
    (tmp_path / "keys").write_bytes(keys.encode())
    subprocess.run([program("excel"), "--script", str(tmp_path / "keys"), str(path)], check=True, timeout=60,
                   env=dict(os.environ, SEMFICE_FONT_DIR=str(folder)))
    return path


def test_the_button_steps_through_the_families_and_back(ui, folder, tmp_path):  # noqa: F811
    step = view_next_font(ui)
    assert font_record(run_excel(tmp_path, "Hamburg" + ENTER + step + pick(1), folder, "a.excf")) == "Noto Serif"
    # the first row is the built-in family again, and nothing is written
    keys = "Hamburg" + ENTER + step + pick(1) + step + pick(0)
    assert font_record(run_excel(tmp_path, keys, folder, "b.excf")) is None
    # a click outside the list only closes it
    assert font_record(run_excel(tmp_path, "Hamburg" + ENTER + step + bs_press(700, 300), folder, "d.excf")) is None
    assert font_record(run_excel(tmp_path, "Hamburg" + ENTER, folder, "c.excf")) is None


def test_the_family_is_kept_and_reaches_the_pdf(ui, folder, tmp_path):  # noqa: F811
    pypdf = pytest.importorskip("pypdf")
    path = run_excel(tmp_path, "Hamburg" + ENTER + view_next_font(ui) + pick(1), folder)
    env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
    # saved again without touching the font: still there
    path = run_excel(tmp_path, "x" + ENTER, folder)
    assert font_record(path) == "Noto Serif"
    subprocess.run([program("excel"), "export", str(path), str(tmp_path / "f.pdf")], check=True, timeout=60, env=env)
    page = pypdf.PdfReader(str(tmp_path / "f.pdf"), strict=True).pages[0]
    names = sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values())
    assert names == ["/SEMFIC+NotoSerif"]


def test_damaged_font_records_are_refused(tmp_path):
    def file(payload):
        return (b"SFSHT1\0\0" + struct.pack("<Q", 1) + struct.pack("<IIII", 0, 0, 11, len(payload)) + payload)
    good = tmp_path / "good.excf"
    good.write_bytes(file(b"Noto Serif"))
    subprocess.run([program("excel"), "query", str(good)], check=True, timeout=30)
    for name, payload in (("empty", b""), ("long", b"x" * 64), ("utf8", b"\xff\xfe")):
        bad = tmp_path / (name + ".excf")
        bad.write_bytes(file(payload))
        assert subprocess.run([program("excel"), "query", str(bad)], capture_output=True, timeout=30).returncode == 1


# ------------------------------------------------------------------- Slides
from test_slides import RELEASE, build, parse, pointer  # noqa: E402


def slides_next_font(ui):  # noqa: F811
    ui.of_ui_set_profile.argtypes = [__import__("ctypes").c_int]
    ui.of_ui_set_profile(1)
    try:
        ui.of_ui_set_tab(0)
        tab = [(x, 12) for x in range(0, 960, 2) if ui.of_ui_ribbon(None, 960, x, 12) == 0x102][0]
        ui.of_ui_set_tab(2)
        points = [(x, y) for y in range(28, 76, 4) for x in range(0, 960, 2)
                  if ui.of_ui_ribbon(None, 960, x, y) == NEXT_FONT]
    finally:
        ui.of_ui_set_profile(0)
        ui.of_ui_set_tab(0)
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return (pointer("\x1d", *tab) + RELEASE
            + pointer("\x1d", (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2) + RELEASE)


def run_slides(tmp_path, keys, folder, initial):
    path = tmp_path / "f.pptf"
    path.write_bytes(initial)
    (tmp_path / "keys").write_bytes(keys.encode())
    subprocess.run([program("slides"), "--script", str(tmp_path / "keys"), str(path)], check=True, timeout=60,
                   env=dict(os.environ, SEMFICE_FONT_DIR=str(folder)))
    return path


def test_slides_keep_the_family_and_use_it_in_the_pdf(ui, folder, tmp_path):  # noqa: F811
    pypdf = pytest.importorskip("pypdf")
    from test_slides import RECT
    deck = build([[dict(type=RECT, x=100, y=100, w=400, h=200, colour=4, text="Hamburgefons")]])
    step = slides_next_font(ui)
    path = run_slides(tmp_path, step + pick(1), folder, deck)
    data = path.read_bytes()
    assert data.endswith(b"FONT" + (10).to_bytes(4, "little") + b"Noto Serif")
    assert parse(data[:-18])[0][0]["text"] == "Hamburgefons"            # the deck itself is untouched
    path = run_slides(tmp_path, "", folder, data)                  # still there after another save
    assert path.read_bytes().endswith(b"Noto Serif")
    env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
    subprocess.run([program("slides"), "export", str(path), str(tmp_path / "f.pdf")], check=True, timeout=60, env=env)
    page = pypdf.PdfReader(str(tmp_path / "f.pdf"), strict=True).pages[0]
    assert sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values()) == ["/SEMFIC+NotoSerif"]
    # a second press goes back to the built-in family: no block
    assert b"FONT" not in run_slides(tmp_path, step + pick(1) + step + pick(0), folder, deck).read_bytes()[-20:]


def test_damaged_font_blocks_are_refused(tmp_path):
    good = build([[]]) + b"FONT" + (10).to_bytes(4, "little") + b"Noto Serif"
    path = tmp_path / "g.pptf"
    path.write_bytes(good)
    assert subprocess.run([program("slides"), "outline", str(path)], capture_output=True).returncode == 0
    for name, tail in (("short", b"FONT" + (10).to_bytes(4, "little") + b"Noto"),
                       ("zero", b"FONT" + (0).to_bytes(4, "little")),
                       ("long", b"FONT" + (64).to_bytes(4, "little") + b"x" * 64),
                       ("junk", b"JUNKJUNKJUNK")):
        bad = tmp_path / (name + ".pptf")
        bad.write_bytes(build([[]]) + tail)
        assert subprocess.run([program("slides"), "outline", str(bad)], capture_output=True).returncode != 0, name


# ------------------------------------------------------------- the background
def background_swatch(ui, index):  # noqa: F811
    ui.of_ui_set_profile.argtypes = [__import__("ctypes").c_int]
    ui.of_ui_set_profile(1)
    try:
        ui.of_ui_set_tab(0)
        tab = [(x, 12) for x in range(0, 960, 2) if ui.of_ui_ribbon(None, 960, x, 12) == 0x102][0]
        ui.of_ui_set_tab(2)
        points = [(x, y) for y in range(28, 76, 2) for x in range(0, 960, 2)
                  if ui.of_ui_ribbon(None, 960, x, y) == 64 + index]
    finally:
        ui.of_ui_set_profile(0)
        ui.of_ui_set_tab(0)
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return (pointer("\x1d", *tab) + RELEASE
            + pointer("\x1d", (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2) + RELEASE)


def test_the_background_is_kept_drawn_and_not_in_undo(ui, tmp_path):  # noqa: F811
    from test_slides import RECT, rendered
    deck = build([[dict(type=RECT, x=100, y=100, w=100, h=100, colour=4, text="")]])
    path = tmp_path / "bg.pptf"
    path.write_bytes(deck)
    (tmp_path / "keys").write_bytes(background_swatch(ui, 3).encode())
    subprocess.run([program("slides"), "--script", str(tmp_path / "keys"), str(path)], check=True, timeout=60)
    data = path.read_bytes()
    assert data.endswith(b"BACK" + (1).to_bytes(4, "little") + bytes([3]))
    width, height, pixel = rendered(tmp_path, data)
    assert pixel(5, 5) != (255, 255, 255) and pixel(5, 5) == pixel(900, 500)
    assert rendered(tmp_path, deck)[2](5, 5) == (255, 255, 255)
    # the white swatch takes it away again
    (tmp_path / "keys").write_bytes(background_swatch(ui, 0).encode())
    subprocess.run([program("slides"), "--script", str(tmp_path / "keys"), str(path)], check=True, timeout=60)
    assert b"BACK" not in path.read_bytes()
    # with a font as well, in the order FONT then BACK
    both = deck + b"FONT" + (10).to_bytes(4, "little") + b"Noto Serif" + b"BACK" + (1).to_bytes(4, "little") + bytes([2])
    path.write_bytes(both)
    assert subprocess.run([program("slides"), "outline", str(path)], capture_output=True).returncode == 0
    for name, tail in (("eight", b"BACK" + (1).to_bytes(4, "little") + bytes([8])),
                       ("two", b"BACK" + (2).to_bytes(4, "little") + bytes([1, 1])),
                       ("cut", b"BACK" + (1).to_bytes(4, "little"))):
        bad = tmp_path / (name + ".pptf")
        bad.write_bytes(deck + tail)
        assert subprocess.run([program("slides"), "outline", str(bad)], capture_output=True).returncode != 0, name


def test_two_faces_with_one_name_are_told_apart_in_the_pdf(folder, tmp_path):
    pypdf = pytest.importorskip("pypdf")
    from test_format import build
    text = "Hamburgefons Hamburgefons"
    runs = [(text[:12], 0), (text[12:], 0x40000)]                    # the document's family, then the serif switch
    raw = b"Noto Serif"
    path = tmp_path / "d.docf"
    path.write_bytes(build(text, runs) + b"FONT" + len(raw).to_bytes(4, "little") + raw)
    env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
    subprocess.run([program("word"), "export", str(path), str(tmp_path / "d.pdf")], check=True, timeout=60, env=env)
    page = pypdf.PdfReader(str(tmp_path / "d.pdf"), strict=True).pages[0]
    names = sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values())
    assert len(names) == 2 and len(set(names)) == 2
    assert names[0] == "/SEMFIC+NotoSerif" and names[1].startswith("/SEMFIC+NotoSerif-")
