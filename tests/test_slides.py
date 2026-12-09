"""MVP matrix, stage 3: slides (see docs/MVP_TESTS.md).

Scripts run through the same handlers as the window; the view is 960 x 640,
which puts the slide at (172, 130), 776 pixels wide.
"""
import ctypes
import os
import struct
import subprocess

import pytest

from conftest import OUT, ROOT
from test_ui import ui  # noqa: F401

EXE = os.path.join(OUT, "slides.exe" if os.name == "nt" else "slides")
TEXT, RECT, ELLIPSE = 1, 2, 3
LEFT, RIGHT, UP, DOWN, HOME, END, DEL, BACK = (chr(i) for i in range(1, 9))
ENTER, IME, SAVEAS, PGUP, PGDN, RELEASE, ESC = "\n", "\x10", "\x12", "\x14", "\x15", "\x16", "\x1f"


def ctrl(letter):
    return "\x1b" + letter


def screen(x, y):
    """Pixels of the slide point (x, y)."""
    return round(172 + x * 776 / 960), round(100 + y * 776 / 960)


def pointer(code, px, py):
    x, y = (px + 4) // 8, (py + 4) // 8
    assert 0 <= x < 128 and 0 <= y < 128      # one script byte each
    return code + chr(x) + chr(y)


def press(x, y):
    return pointer("\x1d", *screen(x, y))


def move(x, y):
    return pointer("\x1e", *screen(x, y))


def click(x, y):
    return press(x, y) + RELEASE


def parse(data):
    assert data[:8] == b"SFSLD1\0\0"
    slides, at = [], 12
    for _ in range(struct.unpack_from("<I", data, 8)[0]):
        count = struct.unpack_from("<I", data, at)[0]
        at += 4
        objects = []
        for _ in range(count):
            kind, x, y, w, h, colour, length = struct.unpack_from("<IiiiiII", data, at)
            at += 28
            objects.append(dict(type=kind, x=x, y=y, w=w, h=h, colour=colour,
                                text=data[at:at + length].decode()))
            at += length
        slides.append(objects)
    assert at == len(data)
    return slides


def build(slides):
    out = b"SFSLD1\0\0" + struct.pack("<I", len(slides))
    for objects in slides:
        out += struct.pack("<I", len(objects))
        for o in objects:
            raw = o.get("text", "").encode()
            out += struct.pack("<IiiiiII", o.get("type", RECT), o.get("x", 100), o.get("y", 100),
                               o.get("w", 200), o.get("h", 100), o.get("colour", 4), len(raw)) + raw
    return out


def run(tmp_path, keys, initial=None, name="deck.pptf"):
    deck = tmp_path / name
    if initial is not None:
        deck.write_bytes(initial)
    script = tmp_path / "keys.bin"
    script.write_bytes(keys.encode())
    p = subprocess.run([EXE, "--script", str(script), str(deck)], cwd=tmp_path, timeout=30)
    assert not list(tmp_path.glob("crash-*.log"))
    return p.returncode, (deck.read_bytes() if deck.exists() else None)


def edit(tmp_path, keys, initial=None):
    code, data = run(tmp_path, keys, initial)
    assert code == 0
    return parse(data)


def test_new_presentation_has_one_empty_slide(tmp_path):
    assert edit(tmp_path, "") == [[]]


def test_text_box_with_vietnamese(tmp_path):
    [[box]] = edit(tmp_path, IME + ctrl("b") + "Tieeu ddeef" + ENTER + "DDoongf ys")
    assert (box["type"], box["text"]) == (TEXT, "Tiêu đề\nĐồng ý")


def test_shapes_take_text_when_selected(tmp_path):
    [[square, oval]] = edit(tmp_path, ctrl("q") + "vuông" + ESC + ctrl("l") + "tròn")
    assert (square["type"], square["text"]) == (RECT, "vuông")
    assert (oval["type"], oval["text"]) == (ELLIPSE, "tròn")


def test_t3_1_drag_moves_the_object(tmp_path):
    start = build([[dict(x=100, y=100, w=300, h=200)]])
    [[o]] = edit(tmp_path, press(250, 200) + move(350, 260) + RELEASE, start)
    assert abs(o["x"] - 200) <= 12 and abs(o["y"] - 160) <= 8
    assert (o["w"], o["h"]) == (300, 200)
    # a click without moving changes nothing and records no undo step
    assert edit(tmp_path, click(250, 200) + ctrl("z"), start) == parse(start)


@pytest.mark.parametrize("handle,to,expect", [
    ((400, 300), (500, 400), (100, 100, 400, 300)),     # bottom right
    ((100, 100), (50, 50), (50, 50, 350, 250)),         # top left
    ((400, 200), (460, 420), (100, 100, 360, 200)),     # right edge only
    ((250, 100), (700, 160), (100, 160, 300, 140)),     # top edge only
    ((400, 300), (0, 0), (100, 100, 16, 16)),           # never smaller than 16
])
def test_t3_1_resize_with_the_eight_handles(tmp_path, handle, to, expect):
    start = build([[dict(x=100, y=100, w=300, h=200)]])
    keys = click(250, 200) + press(*handle) + move(*to) + RELEASE
    [[o]] = edit(tmp_path, keys, start)
    for got, want in zip((o["x"], o["y"], o["w"], o["h"]), expect):
        assert abs(got - want) <= 12, (o, expect)


def test_t3_1_delete_nudge_order_and_undo(tmp_path):
    start = build([[dict(x=40, y=40, text="a"), dict(x=500, y=300, text="b")]])
    pick = click(100, 80)
    assert [o["text"] for o in edit(tmp_path, pick + DEL, start)[0]] == ["b"]
    assert edit(tmp_path, pick + DEL + ctrl("z"), start) == parse(start)
    assert [o["text"] for o in edit(tmp_path, pick + DEL + ctrl("z") + ctrl("y"), start)[0]] == ["b"]
    moved = edit(tmp_path, pick + RIGHT * 3 + DOWN, start)[0][0]
    assert (moved["x"], moved["y"]) == (64, 48)
    assert edit(tmp_path, pick + RIGHT * 3 + ctrl("z"), start) == parse(start)
    order = edit(tmp_path, pick + "\x13" + UP, start)[0]
    assert [o["text"] for o in order] == ["b", "a"]


def test_t3_1_topmost_object_is_picked(tmp_path):
    start = build([[dict(x=100, y=100, text="under"), dict(x=100, y=100, text="over")]])
    assert [o["text"] for o in edit(tmp_path, click(200, 150) + DEL, start)[0]] == ["under"]


def test_text_editing_keys(tmp_path):
    start = build([[dict(type=TEXT, text="đỏ xanh", w=600)]])
    pick = click(300, 150) + ENTER
    assert edit(tmp_path, pick + BACK, start)[0][0]["text"] == "đỏ xan"
    assert edit(tmp_path, pick + HOME + RIGHT + "|", start)[0][0]["text"] == "đ|ỏ xanh"
    assert edit(tmp_path, pick + HOME + DEL + END + "!", start)[0][0]["text"] == "ỏ xanh!"
    assert edit(tmp_path, pick + " vàng" + ctrl("z"), start)[0][0]["text"] == "đỏ xanh"
    # Esc leaves the text; Delete then removes the object itself
    assert edit(tmp_path, pick + ESC + DEL, start) == [[]]


def test_t3_1_five_slides_and_reordering(tmp_path):
    keys = "".join(ctrl("b") + str(i) + ESC + ESC + (ctrl("m") if i < 5 else "") for i in range(1, 6))
    deck = edit(tmp_path, keys)
    assert [s[0]["text"] for s in deck] == list("12345")
    start = build(deck)
    assert [s[0]["text"] for s in edit(tmp_path, ctrl("d"), start)] == list("2345")
    assert [s[0]["text"] for s in edit(tmp_path, PGDN * 2 + ctrl("d"), start)] == list("1245")
    longer = edit(tmp_path, PGDN * 9 + ctrl("m"), start)
    assert longer[:5] == deck and longer[5] == []
    assert edit(tmp_path, ctrl("d") * 7, start) == [[]]
    assert edit(tmp_path, ctrl("d") + ctrl("z"), start) == deck


def test_thumbnail_click_selects_a_slide(tmp_path):
    start = build([[], [], []])
    second = pointer("\x1d", 80, 80 + 10 + 82 + 36) + RELEASE
    deck = edit(tmp_path, second + ctrl("b") + "here", start)
    assert [len(s) for s in deck] == [0, 1, 0]


def ribbon_button(ui_lib, command):
    ui_lib.of_ui_set_profile.argtypes = [ctypes.c_int]
    ui_lib.of_ui_set_profile(1)
    try:
        points = [(x, y) for y in range(28, 76, 4) for x in range(0, 960, 2)
                  if ui_lib.of_ui_ribbon(None, 960, x, y) == command]
    finally:
        ui_lib.of_ui_set_profile(0)
    assert points, command
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return pointer("\x1d", (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2) + RELEASE


def test_ribbon_buttons_and_colours(ui, tmp_path):  # noqa: F811
    add_rect, red, move_down = (ribbon_button(ui, c) for c in (45, 32 + 1, 43))
    [[o]] = edit(tmp_path, add_rect + red)
    assert (o["type"], o["colour"]) == (RECT, 1)
    start = build([[dict(text="one")], [dict(text="two")]])
    assert [s[0]["text"] for s in edit(tmp_path, move_down, start)] == ["two", "one"]


def test_presentation_mode(tmp_path):
    start = build([[], [], []])
    # arrows, space and click advance; nothing can be edited while showing
    keys = ctrl("r") + RIGHT + " " + LEFT + ctrl("b") + "ignored" + ESC + ctrl("b") + "here"
    deck = edit(tmp_path, keys, start)
    assert [[o["text"] for o in s] for s in deck] == [[], ["here"], []]


def test_save_as_uses_the_presentation_extension(tmp_path):
    code, _ = run(tmp_path, ctrl("b") + "x" + ESC + SAVEAS + BACK * 20 + "bài nói" + ENTER)
    assert code == 0
    assert parse((tmp_path / "bài nói.pptf").read_bytes())[0][0]["text"] == "x"


@pytest.mark.parametrize("damage", [
    lambda d: d[:-1], lambda d: d + b"x", lambda d: b"SFSLD2" + d[6:],
    lambda d: d[:8] + struct.pack("<I", 999) + d[12:],
    lambda d: d[:16] + struct.pack("<I", 9) + d[20:],          # object type
    lambda d: d[:28] + struct.pack("<i", -5) + d[32:],         # width
    lambda d: d.replace(b"abc", b"a\xffc"),
])
def test_damaged_presentations_are_refused(tmp_path, damage):
    bad = damage(build([[dict(text="abc")]]))
    code, after = run(tmp_path, ctrl("b") + "x", bad)
    assert code != 0 and after == bad


def test_t3_2_outline(tmp_path):
    deck = tmp_path / "d.pptf"
    deck.write_bytes(build([[dict(text="Tiêu đề"), dict(text="dòng 1\ndòng 2")], [], [dict(text="Hết")]]))
    p = subprocess.run([EXE, "outline", str(deck)], capture_output=True, timeout=30)
    assert p.returncode == 0
    assert p.stdout.decode() == "## Slide 1\n- Tiêu đề\n- dòng 1\n- dòng 2\n\n## Slide 2\n\n## Slide 3\n- Hết\n"
    missing = subprocess.run([EXE, "outline", str(tmp_path / "no.pptf")], capture_output=True, timeout=30)
    assert missing.returncode != 0 and missing.stderr and not missing.stdout


def render(tmp_path, slides, number=1):
    deck, out = tmp_path / "r.pptf", tmp_path / "r.bmp"
    deck.write_bytes(build(slides))
    p = subprocess.run([EXE, "render", str(deck), str(out), str(number)], cwd=tmp_path, timeout=30)
    assert p.returncode == 0
    data = out.read_bytes()
    assert struct.unpack_from("<ii", data, 18) == (960, -540)
    return data, [v & 0xFFFFFF for v in struct.unpack_from(f"<{960 * 540}I", data, 54)]


def test_t3_2_rendering_places_the_shapes(tmp_path):
    slides = [[dict(type=RECT, x=100, y=100, w=200, h=100, colour=1),
               dict(type=ELLIPSE, x=600, y=300, w=200, h=200, colour=3)], []]
    _, px = render(tmp_path, slides)
    at = lambda x, y: px[y * 960 + x]
    assert at(200, 150) == 0xC00000 and at(99, 150) == 0xFFFFFF and at(299, 199) == 0xC00000
    assert at(700, 400) == 0x00803C and at(605, 305) == 0xFFFFFF      # outside the ellipse
    _, second = render(tmp_path, slides, 2)
    assert set(second) == {0xFFFFFF}


def test_t3_2_golden_slide(tmp_path):
    """The same picture on both systems (SEMFICE_UPDATE_GOLDEN=1 to renew)."""
    scene = [[dict(type=TEXT, x=60, y=40, w=840, h=80, colour=4, text="Bài thuyết trình đầu tiên"),
              dict(type=TEXT, x=60, y=140, w=420, h=300, colour=0,
                   text="Dòng một: tiếng Việt có dấu\nDòng hai dài hơn để phải tự xuống hàng trong khung chữ"),
              dict(type=RECT, x=540, y=160, w=320, h=140, colour=2, text="Chữ trong hình"),
              dict(type=ELLIPSE, x=620, y=330, w=180, h=150, colour=5)]]
    data, _ = render(tmp_path, scene)
    path = os.path.join(ROOT, "tests", "golden", "slide.bmp")
    if os.environ.get("SEMFICE_UPDATE_GOLDEN"):
        with open(path, "wb") as fh:
            fh.write(data)
    with open(path, "rb") as fh:
        assert fh.read() == data


PICTURE = 0


def bmp(width, height, bits=24, top_down=False, masks=False):
    """A test picture: red grows to the right, green downwards."""
    colour = lambda x, y: (x * 255 // max(width - 1, 1), y * 255 // max(height - 1, 1), 128)
    rows = []
    for y in range(height):
        row = b"".join(bytes(colour(x, y)[::-1]) + (b"\xff" if bits == 32 else b"") for x in range(width))
        rows.append(row + b"\0" * (-len(row) % 4))
    pixels = b"".join(rows if top_down else rows[::-1])
    extra = struct.pack("<III", 0xFF0000, 0xFF00, 0xFF) if masks else b""
    offset = 54 + len(extra)
    head = struct.pack("<IiiHHIIiiII", 40, width, -height if top_down else height, 1, bits,
                       3 if masks else 0, len(pixels), 2835, 2835, 0, 0)
    return b"BM" + struct.pack("<IHHI", offset + len(pixels), 0, 0, offset) + head + extra + pixels


def with_picture(data, x=100, y=100, w=200, h=100):
    return (b"SFSLD1\0\0" + struct.pack("<II", 1, 1)
            + struct.pack("<IiiiiII", PICTURE, x, y, w, h, 0, len(data)) + data)


def pictures_in(data):
    found, at = [], 12
    for _ in range(struct.unpack_from("<I", data, 8)[0]):
        count = struct.unpack_from("<I", data, at)[0]
        at += 4
        for _ in range(count):
            kind, x, y, w, h, colour, length = struct.unpack_from("<IiiiiII", data, at)
            at += 28
            found.append((kind, (x, y, w, h), data[at:at + length]))
            at += length
    assert at == len(data)
    return found


@pytest.mark.parametrize("size,box", [((40, 30), (460, 255, 40, 30)), ((1200, 300), (180, 195, 600, 150)),
                                      ((200, 800), (430, 70, 100, 400))])
def test_t3_1_insert_a_picture(ui, tmp_path, size, box):  # noqa: F811
    source = bmp(*size)
    (tmp_path / "ảnh.bmp").write_bytes(source)
    keys = ribbon_button(ui, 54) + "ảnh.bmp" + ENTER + "chữ bị bỏ qua"
    code, data = run(tmp_path, keys)
    assert code == 0
    assert pictures_in(data) == [(PICTURE, box, source)]


def test_pictures_move_resize_undo_and_delete(tmp_path):
    source = bmp(20, 10, 32)
    start = with_picture(source, 100, 100, 300, 200)
    code, data = run(tmp_path, press(250, 200) + move(350, 260) + RELEASE, start)
    [(_, (x, y, w, h), kept)] = pictures_in(data)
    assert abs(x - 200) <= 12 and (w, h, kept) == (300, 200, source)
    pick = click(250, 200)
    code, data = run(tmp_path, pick + DEL, start)
    assert pictures_in(data) == []
    code, data = run(tmp_path, pick + DEL + ctrl("z"), start)
    assert data == start
    code, data = run(tmp_path, pick + DEL + ctrl("z") + ctrl("y") + ctrl("z"), start)
    assert data == start
    code, data = run(tmp_path, pick + press(400, 300) + move(500, 400) + RELEASE, start)
    assert abs(pictures_in(data)[0][1][2] - 400) <= 12


def test_a_cancelled_or_wrong_picture_changes_nothing(ui, tmp_path):  # noqa: F811
    (tmp_path / "bad.bmp").write_bytes(b"BM not really")
    (tmp_path / "rle.bmp").write_bytes(bmp(4, 4)[:30] + struct.pack("<I", 1) + bmp(4, 4)[34:])
    add = ribbon_button(ui, 54)
    for keys in (add + ESC, add + "bad.bmp" + ENTER, add + "rle.bmp" + ENTER):
        code, data = run(tmp_path, keys + ESC + ctrl("s"), build([[]]))
        assert data == build([[]]), keys


@pytest.mark.parametrize("damage", [
    lambda d: d[:-10], lambda d: d[:20] + struct.pack("<i", 100000) + d[24:],
    lambda d: d[:10] + struct.pack("<I", 10 ** 9) + d[14:], lambda d: b"XX" + d[2:],
])
def test_damaged_pictures_are_refused(tmp_path, damage):
    bad = with_picture(damage(bmp(8, 8)))
    code, data = run(tmp_path, ctrl("m"), bad)
    assert code != 0 or data == bad


def rendered(tmp_path, data):
    deck = tmp_path / "r.pptf"
    deck.write_bytes(data)
    subprocess.run([EXE, "render", str(deck), str(tmp_path / "r.bmp")], check=True)
    out = (tmp_path / "r.bmp").read_bytes()
    offset = struct.unpack_from("<I", out, 10)[0]
    width, height = struct.unpack_from("<ii", out, 18)

    def pixel(x, y):
        row = y if height < 0 else height - 1 - y
        b, g, r = out[offset + (row * width + x) * 4:][:3]
        return r, g, b

    return width, abs(height), pixel


@pytest.mark.parametrize("bits,top_down,masks", [(24, False, False), (24, True, False),
                                                 (32, False, False), (32, True, True)])
def test_every_bmp_layout_is_drawn_the_right_way_up(tmp_path, bits, top_down, masks):
    width, height, pixel = rendered(tmp_path, with_picture(bmp(31, 17, bits, top_down, masks),
                                                           0, 0, 960, 540))
    close_to = lambda got, want: all(abs(a - b) <= 20 for a, b in zip(got, want))
    assert close_to(pixel(2, 2), (0, 0, 128))
    assert close_to(pixel(width - 3, 2), (255, 0, 128))
    assert close_to(pixel(2, height - 3), (0, 255, 128))


def test_pictures_are_exported_to_pdf(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    source = bmp(13, 7)
    one = struct.pack("<IiiiiII", PICTURE, 10, 20, 130, 70, 0, len(source)) + source
    deck, out = tmp_path / "d.pptf", tmp_path / "d.pdf"
    deck.write_bytes(b"SFSLD1\0\0" + struct.pack("<II", 2, 2) + one + one + struct.pack("<I", 0))
    subprocess.run([EXE, "export", str(deck), str(out)], check=True, timeout=30)
    reader = pypdf.PdfReader(str(out), strict=True)
    images = reader.pages[0]["/Resources"]["/XObject"]
    assert len(images) == 2
    picture = images["/Im0"]
    assert (picture["/Width"], picture["/Height"]) == (13, 7)
    rgb = picture.get_data()
    assert len(rgb) == 13 * 7 * 3
    assert rgb[:3] == bytes((0, 0, 128)) and rgb[-3:] == bytes((255, 255, 128))
    assert b"/Im0 Do" in reader.pages[0].get_contents().get_data()


LINE, ARROW = 4, 5
FLIP_H, FLIP_V = 8, 16


def shape(o):
    return o["x"], o["y"], o["w"], o["h"], o["colour"]


def close(got, want, slack=12):
    assert got[4] == want[4] and all(abs(a - b) <= slack for a, b in zip(got[:4], want[:4])), (got, want)


def test_t3_1_lines_and_arrows_from_the_ribbon(ui, tmp_path):  # noqa: F811
    line, arrow = ribbon_button(ui, 52), ribbon_button(ui, 53)
    [[a, b]] = edit(tmp_path, line + "chữ bị bỏ qua" + ENTER + arrow)
    assert (a["type"], shape(a), a["text"]) == (LINE, (330, 270, 300, 0, 4), "")
    assert (b["type"], shape(b)) == (ARROW, (350, 290, 300, 0, 4))


def test_t3_1_dragging_the_ends_of_a_line(tmp_path):
    start = build([[dict(type=ARROW, x=330, y=270, w=300, h=0)]])
    pick = click(480, 270)
    # the head past the tail and downwards: the arrow now points left and down
    [[o]] = edit(tmp_path, pick + press(630, 270) + move(130, 400) + RELEASE, start)
    close(shape(o), (130, 270, 200, 130, 4 | FLIP_H))
    # then the tail, above: it points left and up from a start on the right
    [[p]] = edit(tmp_path, click(230, 335) + press(330, 270) + move(400, 450) + RELEASE, build([[o]]))
    close(shape(p), (130, 400, 270, 50, 4 | FLIP_H | FLIP_V))
    # nearly level snaps to level
    [[q]] = edit(tmp_path, pick + press(630, 270) + move(700, 274) + RELEASE, start)
    assert q["h"] == 0 and abs(q["w"] - 370) <= 12


def test_t3_1_lines_move_recolour_and_hit_only_near_the_line(ui, tmp_path):  # noqa: F811
    diagonal = dict(type=LINE, x=100, y=100, w=400, h=300, colour=4 | FLIP_V)
    start = build([[diagonal]])
    # the box's top left corner is far from this line: nothing to delete
    assert edit(tmp_path, click(150, 130) + DEL, start) == parse(start)
    assert edit(tmp_path, click(300, 250) + DEL, start) == [[]]
    [[o]] = edit(tmp_path, press(300, 250) + move(350, 300) + RELEASE, start)
    close(shape(o), (150, 150, 400, 300, 4 | FLIP_V))
    [[o]] = edit(tmp_path, click(300, 250) + ribbon_button(ui, 33), start)
    assert o["colour"] == 1 | FLIP_V
    level = build([[dict(type=LINE, x=100, y=200, w=400, h=0)]])
    [[o]] = edit(tmp_path, press(300, 200) + move(300, 300) + RELEASE, level)
    assert o["h"] == 0 and abs(o["y"] - 300) <= 8


def test_line_colour_bits_are_only_valid_for_lines(tmp_path):
    bad = build([[dict(type=RECT, colour=4 | FLIP_H)]])
    code, data = run(tmp_path, "x", bad)
    assert data == bad


def test_lines_are_drawn(tmp_path):
    deck = tmp_path / "l.pptf"
    pictures = []
    for kind in (LINE, ARROW):
        deck.write_bytes(build([[dict(type=kind, x=100, y=270, w=760, h=0, colour=1)]]))
        subprocess.run([EXE, "render", str(deck), str(tmp_path / "l.bmp")], check=True)
        pictures.append((tmp_path / "l.bmp").read_bytes())
    deck.write_bytes(build([[]]))
    subprocess.run([EXE, "render", str(deck), str(tmp_path / "e.bmp")], check=True)
    empty = (tmp_path / "e.bmp").read_bytes()
    changed = [sum(p[i:i + 4] != empty[i:i + 4] for i in range(54, len(empty), 4)) for p in pictures]
    assert changed[0] > 500 and changed[1] > changed[0] + 40, changed


def test_every_button_fits_in_the_default_window(ui):  # noqa: F811
    for command in (40, 78, 41, 42, 43, 44, 45, 46, 52, 53, 54, 47, 48, 49, *range(32, 40)):
        ribbon_button(ui, command)


def pdf_deck():
    return build([
        [dict(type=TEXT, x=60, y=40, w=700, h=90, colour=0, text="Đề cương quý 1"),
         dict(type=RECT, x=80, y=200, w=220, h=130, text="Bắt đầu"),
         dict(type=ELLIPSE, x=640, y=300, w=240, h=150, colour=2, text="Kết thúc"),
         dict(type=ARROW, x=300, y=265, w=340, h=110)],
        [],
        [dict(type=LINE, x=-200, y=-100, w=3000, h=900, colour=1)],
    ])


def test_t3_2_export_to_pdf(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    deck, out = tmp_path / "d.pptf", tmp_path / "d.pdf"
    deck.write_bytes(pdf_deck())
    subprocess.run([EXE, "export", str(deck), str(out)], check=True, timeout=30)
    reader = pypdf.PdfReader(str(out), strict=True)
    assert len(reader.pages) == 3
    assert all([float(v) for v in page.mediabox] == [0, 0, 960, 540] for page in reader.pages)
    assert reader.pages[0].extract_text().split("\n") == ["Đề cương quý 1", "Bắt đầu", "Kết thúc"]
    first, second, third = (page.get_contents().get_data() for page in reader.pages)
    assert b" c " in first.replace(b" c\n", b" c ") and b" l S" in first      # curves, strokes
    assert b" l S" not in second and b" re f" in second
    assert b"-200.000" in third and b"W n" in third                           # clipped to the slide
    assert deck.read_bytes() == pdf_deck()
    again = tmp_path / "again.pdf"
    subprocess.run([EXE, "export", str(deck), "-o", str(again)], check=True, timeout=30)
    assert again.read_bytes() == out.read_bytes()


def test_t3_2_ctrl_p_writes_beside_the_file(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    edit(tmp_path, ctrl("p"), pdf_deck())
    assert len(pypdf.PdfReader(str(tmp_path / "deck.pdf"), strict=True).pages) == 3


def test_export_errors(tmp_path):
    missing = subprocess.run([EXE, "export", str(tmp_path / "no.pptf"), str(tmp_path / "o.pdf")],
                             capture_output=True)
    assert missing.returncode == 1 and not (tmp_path / "o.pdf").exists()
    deck = tmp_path / "d.pptf"
    deck.write_bytes(build([[]]))
    assert subprocess.run([EXE, "export", str(deck)], capture_output=True).returncode == 1
    bad = subprocess.run([EXE, "export", str(deck), str(tmp_path / "no" / "o.pdf")], capture_output=True)
    assert bad.returncode == 1


def texts(deck):
    return [[o["text"] for o in s] for s in deck]


def test_duplicating_a_slide(tmp_path):
    start = build([[dict(type=TEXT, x=60, y=40, w=700, h=90, colour=0, text="Đề cương"),
                    dict(type=RECT, x=80, y=200, w=220, h=130, colour=3, text="ô")], []])
    deck = edit(tmp_path, ctrl("j"), start)
    assert deck[0] == deck[1] and deck[2] == [] and len(deck) == 3
    # the copy is its own: changing it leaves the original alone
    changed = edit(tmp_path, ctrl("j") + ctrl("b") + "mới", start)
    assert changed[0] == deck[0] and len(changed[1]) == 3
    assert edit(tmp_path, ctrl("j") + ctrl("z"), start) == edit(tmp_path, "", start)


def thumb(number):
    return 80, 80 + 10 + 82 * number + 36


def test_dragging_thumbnails_reorders_slides(tmp_path):
    start = build([[dict(type=TEXT, x=60, y=40, w=300, h=90, colour=0, text=t)] for t in "abcd"])

    def drag(a, *b):
        keys = pointer("\x1d", *thumb(a)) + "".join(pointer("\x1e", *thumb(n)) for n in b) + RELEASE
        return [s[0]["text"] for s in edit(tmp_path, keys, start)]

    assert drag(0, 2) == list("bcad")
    assert drag(3, 1) == list("adbc")
    assert drag(1, 2, 3) == list("acdb")
    assert drag(1, 1) == list("abcd")
    assert drag(0, 5) == list("bcda")                # past the end: last
    # one drag is one undo step
    keys = pointer("\x1d", *thumb(0)) + pointer("\x1e", *thumb(1)) + pointer("\x1e", *thumb(3)) + RELEASE
    assert [s[0]["text"] for s in edit(tmp_path, keys + ctrl("z"), start)] == list("abcd")


def test_png_and_jpeg_pictures(ui, tmp_path):  # noqa: F811
    PIL = pytest.importorskip("PIL.Image")
    import io
    from test_pictures import png
    rows = [[(x * 6) & 255, (y * 8) & 255, 90] for y in range(30) for x in [0]]
    rows = [sum(([(x * 6) & 255, (y * 8) & 255, 90] for x in range(40)), []) for y in range(30)]
    as_png = png(40, 30, 2, 8, rows)
    out = io.BytesIO()
    PIL.new("RGB", (40, 30), (200, 30, 30)).save(out, "JPEG", quality=90)
    for name, source in (("a.png", as_png), ("b.jpg", out.getvalue())):
        (tmp_path / name).write_bytes(source)
        code, data = run(tmp_path, ribbon_button(ui, 54) + name + ENTER, name=name + ".pptf")
        assert code == 0
        assert pictures_in(data) == [(PICTURE, (460, 255, 40, 30), source)], name
        # and it shows, when the file is opened again
        width, height, pixel = rendered(tmp_path, data)
        x, y = 480, 270                       # the render is the slide itself, 960 x 540
        assert pixel(x, y) != (255, 255, 255), name
    assert pixel(480, 270)[0] > 150                          # the red JPEG


def test_png_pictures_reach_the_pdf(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    from test_pictures import png
    source = png(5, 3, 6, 8, [[255, 0, 0, 255] * 5, [0, 255, 0, 128] * 5, [0, 0, 255, 0] * 5])
    one = struct.pack("<IiiiiII", PICTURE, 10, 20, 130, 70, 0, len(source)) + source
    deck, out = tmp_path / "d.pptf", tmp_path / "d.pdf"
    deck.write_bytes(b"SFSLD1\0\0" + struct.pack("<II", 1, 1) + one)
    subprocess.run([EXE, "export", str(deck), str(out)], check=True, timeout=30)
    image = pypdf.PdfReader(str(out), strict=True).pages[0]["/Resources"]["/XObject"]["/Im0"]
    rgb = image.get_data()
    assert (image["/Width"], image["/Height"]) == (5, 3)
    # the half-transparent green and the clear blue are laid over white
    assert rgb[:3] == bytes((255, 0, 0)) and rgb[15:18] == bytes((127, 255, 127)) and rgb[30:33] == bytes((255, 255, 255))


ROUND = 32                       # in the colour field of a rectangle


def test_rounded_rectangles(ui, tmp_path):  # noqa: F811
    deck = build([[dict(type=RECT, x=100, y=100, w=300, h=150, colour=ROUND | 3, text="bo góc")]])
    # kept as it is, and the colour button leaves the rounding alone
    assert edit(tmp_path, "", deck)[0][0]["colour"] == ROUND | 3
    again = edit(tmp_path, ribbon_button(ui, 32 + 1), deck)
    assert again[0][0]["colour"] == ROUND | 1 or again[0][0]["colour"] & ROUND
    # the Rounded button adds one, with the same default size as a rectangle
    added = edit(tmp_path, ribbon_button(ui, 88), build([[]]))
    assert [(o["type"], o["colour"] & ROUND, o["colour"] & 7) for o in added[0]] == [(RECT, ROUND, 4)]
    # damaged colour fields are refused
    bad = build([[dict(type=RECT, colour=1 << 20)]])
    path = tmp_path / "bad.pptf"
    path.write_bytes(bad)
    assert subprocess.run([EXE, "outline", str(path)], capture_output=True).returncode != 0


def test_the_corners_are_cut_on_screen(tmp_path):
    def corner(colour):
        deck = build([[dict(type=RECT, x=100, y=100, w=300, h=150, colour=colour)]])
        width, height, pixel = rendered(tmp_path, deck)
        return pixel(101, 101), pixel(250, 175), pixel(399, 249)
    square, rounded = corner(4), corner(ROUND | 4)
    assert square[0] == square[1] == square[2] != (255, 255, 255)
    assert rounded[0] == (255, 255, 255) and rounded[2] == (255, 255, 255) and rounded[1] == square[1]


def test_rounded_rectangles_reach_the_pdf(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    deck = tmp_path / "r.pptf"
    deck.write_bytes(build([[dict(type=RECT, x=100, y=100, w=300, h=150, colour=ROUND | 3, text="bo góc")]]))
    subprocess.run([EXE, "export", str(deck), str(tmp_path / "r.pdf")], check=True, timeout=30)
    page = pypdf.PdfReader(str(tmp_path / "r.pdf"), strict=True).pages[0]
    content = page.get_contents().get_data().decode()
    assert content.count(" c\n") + content.count(" c ") >= 4 and " re f" not in content.split("W n")[-1].split("BT")[0].replace(" re W n", "")
    assert page.extract_text().split() == ["bo", "góc"]


# --------------------------------------------------- the text of a shape
BOLD_T, ITALIC_T, UNDER_T, GROW_T, SHRINK_T, LEFT_T, CENTRE_T, RIGHT_T = 12, 13, 14, 15, 16, 20, 21, 22
TS_BOLD, TS_ITALIC, TS_UNDER = 0x40, 0x80, 0x100
TS_ALIGN, TS_SIZE = 0x600, 0x3800


_format_cache = {}


def format_tab(ui_lib, command):
    if command not in _format_cache:
        _format_cache[command] = _format_tab(ui_lib, command)
    return _format_cache[command]


def _format_tab(ui_lib, command):
    """Open the Format tab (the fourth) of the slides and press a button there."""
    ui_lib.of_ui_set_profile.argtypes = [ctypes.c_int]
    ui_lib.of_ui_set_profile(1)
    try:
        ui_lib.of_ui_set_tab(0)
        tab = [(x, 12) for x in range(0, 960, 2) if ui_lib.of_ui_ribbon(None, 960, x, 12) == 0x103][0]
        ui_lib.of_ui_set_tab(3)
        points = [(x, y) for y in range(28, 76, 4) for x in range(0, 960, 2)
                  if ui_lib.of_ui_ribbon(None, 960, x, y) == command]
    finally:
        ui_lib.of_ui_set_tab(0)
        ui_lib.of_ui_set_profile(0)
    assert points, command
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    click = lambda px, py: pointer("\x1d", px, py) + RELEASE
    return click(*tab) + click((min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2)


def one_shape(colour=4, text="chữ"):
    return build([[dict(type=RECT, x=100, y=100, w=400, h=150, colour=colour, text=text)]])


def test_text_style_buttons(ui, tmp_path):  # noqa: F811
    deck = one_shape()
    select = click(300, 160)                                    # the shape
    got = lambda keys: edit(tmp_path, select + keys, deck)[0][0]["colour"]
    assert got(format_tab(ui, BOLD_T)) == 4 | TS_BOLD
    assert got(format_tab(ui, BOLD_T) + format_tab(ui, BOLD_T)) == 4
    assert got(format_tab(ui, ITALIC_T) + format_tab(ui, UNDER_T)) == 4 | TS_ITALIC | TS_UNDER
    assert got(format_tab(ui, CENTRE_T)) == 4 | (1 << 9)
    assert got(format_tab(ui, RIGHT_T) + format_tab(ui, LEFT_T)) == 4
    # sizes: one step is a field of 0 xor 3; up from the usual and down from it
    up, down = got(format_tab(ui, GROW_T)), got(format_tab(ui, SHRINK_T))
    assert (up & TS_SIZE) >> 11 == 4 ^ 3 and (down & TS_SIZE) >> 11 == 2 ^ 3
    most = got(format_tab(ui, GROW_T) * 12)
    least = got(format_tab(ui, SHRINK_T) * 12)
    assert (most & TS_SIZE) >> 11 == 7 ^ 3 and (least & TS_SIZE) >> 11 == 0 ^ 3
    # the colour buttons keep the formatting; undo takes a step back
    colour = pointer("", 30, 12) + RELEASE + ribbon_button(ui, 32 + 1)           # back on Home
    assert got(format_tab(ui, BOLD_T) + colour) == 1 | TS_BOLD
    assert got(format_tab(ui, BOLD_T) + format_tab(ui, ITALIC_T) + ctrl("z")) == 4 | TS_BOLD
    # nothing happens with nothing selected, or a picture or a line
    assert edit(tmp_path, format_tab(ui, BOLD_T), deck)[0][0]["colour"] == 4


def shape_pixels(tmp_path, colour, text="Hamburgefons"):
    """The pixels of the shape's box that are not its fill: its text."""
    deck = tmp_path / "r.pptf"
    deck.write_bytes(one_shape(colour, text))
    subprocess.run([EXE, "render", str(deck), str(tmp_path / "r.bmp")], check=True)
    raw = (tmp_path / "r.bmp").read_bytes()
    offset = struct.unpack_from("<I", raw, 10)[0]
    width, height = struct.unpack_from("<ii", raw, 18)
    rows = []
    for y in range(100, 250):
        start = offset + ((y if height < 0 else -height - 1 - y) * 0 + y) * width * 4
        rows.append(raw[start + 100 * 4:start + 500 * 4])
    fill = rows[140][(480 - 100) * 4:(480 - 100) * 4 + 4]
    return [(x + 100, y + 100) for y, row in enumerate(rows) for x in range(400) if row[x * 4:x * 4 + 4] != fill]


def test_text_style_is_drawn(tmp_path):
    plain = shape_pixels(tmp_path, 4)
    bold, italic = shape_pixels(tmp_path, 4 | TS_BOLD), shape_pixels(tmp_path, 4 | TS_ITALIC)
    assert plain and len(bold) > len(plain) and italic != plain
    # larger text takes more room, centred text starts further in, right text further still
    assert len(shape_pixels(tmp_path, 4 | ((4 ^ 3) << 11))) > len(plain) * 1.5
    left, centre, right = (min(x for x, _ in shape_pixels(tmp_path, 4 | (a << 9))) for a in (0, 1, 2))
    assert left < centre < right
    flat, under = shape_pixels(tmp_path, 4, "MIM"), shape_pixels(tmp_path, 4 | TS_UNDER, "MIM")   # no descenders
    ys = sorted({y for _, y in under} - {y for _, y in flat})
    assert len(under) > len(flat) and ys and max(ys) - min(ys) <= 2     # a thin line below the text


def test_text_style_in_the_pdf(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    deck = tmp_path / "t.pptf"
    deck.write_bytes(one_shape(4 | TS_BOLD | TS_ITALIC | (1 << 9), "Chữ đậm nghiêng"))
    subprocess.run([EXE, "export", str(deck), str(tmp_path / "t.pdf")], check=True, timeout=30)
    page = pypdf.PdfReader(str(tmp_path / "t.pdf"), strict=True).pages[0]
    assert page.extract_text().split() == ["Chữ", "đậm", "nghiêng"]
    names = sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values())
    assert any("BoldItalic" in n for n in names), names


OUTLINE_ON = 0x4000


def test_outline_colour_buttons(ui, tmp_path):  # noqa: F811
    deck = one_shape()
    select = click(300, 160)
    got = lambda keys: edit(tmp_path, select + keys, deck)[0][0]["colour"]
    assert got(format_tab(ui, 96 + 1)) == 4 | OUTLINE_ON | (1 << 15)
    assert got(format_tab(ui, 96 + 5) + format_tab(ui, 96 + 2)) == 4 | OUTLINE_ON | (2 << 15)
    assert got(format_tab(ui, 96 + 1) + format_tab(ui, 104)) == 4              # no outline again
    # a new fill colour keeps the outline; undo takes the outline away
    outline = format_tab(ui, 96 + 1)
    ui.of_ui_set_tab(0)                                         # the lookup of a Home button needs Home
    fill = pointer("", 30, 12) + RELEASE + ribbon_button(ui, 32 + 3)
    assert got(outline + fill) == 3 | OUTLINE_ON | (1 << 15)
    assert got(outline + ctrl("z")) == 4
    # nothing selected: nothing happens
    assert edit(tmp_path, format_tab(ui, 96 + 1), deck)[0][0]["colour"] == 4


TS_BULLET = 0x40000


def test_bullet_button_toggles_and_keeps_the_rest(ui, tmp_path):  # noqa: F811
    deck = one_shape()
    select = click(300, 160)
    got = lambda keys: edit(tmp_path, select + keys, deck)[0][0]["colour"]
    assert got(format_tab(ui, 24)) == 4 | TS_BULLET
    assert got(format_tab(ui, 24) * 2) == 4
    assert got(format_tab(ui, 24) + format_tab(ui, BOLD_T)) == 4 | TS_BULLET | TS_BOLD
    assert got(format_tab(ui, 24) + format_tab(ui, 96 + 1)) == 4 | TS_BULLET | OUTLINE_ON | (1 << 15)
    assert edit(tmp_path, format_tab(ui, 24), deck)[0][0]["colour"] == 4         # nothing selected


def test_bullets_are_drawn_before_each_paragraph(tmp_path):
    pypdf = pytest.importorskip("pypdf")

    def words(colour):
        deck = tmp_path / "b.pptf"
        deck.write_bytes(build([[dict(type=RECT, x=100, y=100, w=400, h=200, colour=colour, text="one\ntwo")]]))
        subprocess.run([EXE, "export", str(deck), str(tmp_path / "b.pdf")], check=True, timeout=30)
        return pypdf.PdfReader(str(tmp_path / "b.pdf"), strict=True).pages[0].extract_text().split()
    assert words(4) == ["one", "two"]
    assert words(4 | TS_BULLET).count("•") == 2                               # one for each paragraph


TS_SERIF = 0x80000


def test_serif_button_and_the_family_reaches_screen_and_pdf(ui, tmp_path):  # noqa: F811
    deck = one_shape()
    select = click(300, 160)
    got = lambda keys: edit(tmp_path, select + keys, deck)[0][0]["colour"]
    assert got(format_tab(ui, 63)) == 4 | TS_SERIF
    assert got(format_tab(ui, 63) * 2) == 4
    assert got(format_tab(ui, 63) + format_tab(ui, BOLD_T)) == 4 | TS_SERIF | TS_BOLD
    # the letters differ on screen, and the PDF names the serif font
    sans = build([[dict(type=RECT, x=100, y=100, w=400, h=200, colour=4, text="Hamburgefons")]])
    serif = build([[dict(type=RECT, x=100, y=100, w=400, h=200, colour=4 | TS_SERIF, text="Hamburgefons")]])
    def ink(deck):
        width, height, pixel = rendered(tmp_path, deck)
        return [pixel(x, y) for y in range(100, 160, 2) for x in range(100, 300, 2)]
    assert ink(sans) != ink(serif)                                   # other letter shapes
    a, b = tmp_path / "a.pptf", tmp_path / "b.pptf"
    a.write_bytes(sans)
    b.write_bytes(serif)
    for name, source in (("a", a), ("b", b)):
        subprocess.run([EXE, "export", str(source), str(tmp_path / (name + ".pdf"))], check=True, timeout=30)
    assert b"NotoSerif" in (tmp_path / "b.pdf").read_bytes()
    assert b"NotoSerif" not in (tmp_path / "a.pdf").read_bytes()


def test_layout_buttons_and_the_hint_of_an_empty_box(ui, tmp_path):  # noqa: F811
    title, body = ribbon_button(ui, 111), ribbon_button(ui, 112)
    [[t]] = edit(tmp_path, title + "Hello", build([[]]))
    assert (t["type"], t["text"], t["colour"]) == (TEXT, "Hello", TS_BOLD | (1 << 9) | (5 << 11))
    assert (t["x"], t["y"], t["w"]) == (60, 40, 840)
    [[content, t]] = edit(tmp_path, body + "Head", build([[]]))
    assert (t["text"], t["colour"] & TS_BOLD) == ("Head", TS_BOLD)
    assert content["colour"] == 0x40000 | (1 << 11) and content["text"] == ""
    # the empty boxes say "Click to add text" in the editor, and nowhere else
    start = build([[dict(type=TEXT, x=100, y=100, w=400, h=100, colour=0, text="")]])
    path = tmp_path / "h.pptf"
    path.write_bytes(start)
    grey = bytes([0xA6, 0xA0, 0x9A])
    subprocess.run([EXE, "render", str(path), str(tmp_path / "w.bmp"), "--window"], check=True, timeout=30)
    subprocess.run([EXE, "render", str(path), str(tmp_path / "s.bmp")], check=True, timeout=30)
    assert (tmp_path / "w.bmp").read_bytes().count(grey) > 20
    assert (tmp_path / "s.bmp").read_bytes().count(grey) == 0


def test_copy_cut_and_paste_of_objects_and_text(tmp_path):
    deck = one_shape()
    select = click(300, 160)
    base = parse(deck)[0][0]
    # copy and paste: a second object a little lower and to the right, with the same text
    both = edit(tmp_path, select + ctrl("c") + ctrl("v"), deck)[0]
    assert len(both) == 2 and both[0] == base
    assert both[1]["text"] == base["text"] and both[1]["colour"] == base["colour"]
    assert (both[1]["x"], both[1]["y"]) == (base["x"] + 24, base["y"] + 24)
    # cut takes it away, paste brings it back
    gone = edit(tmp_path, select + ctrl("x"), deck)[0]
    assert gone == []
    back = edit(tmp_path, select + ctrl("x") + ctrl("v"), deck)[0]
    assert len(back) == 1 and back[0]["text"] == base["text"] and back[0]["x"] == base["x"] + 24
    # one undo step for a paste
    assert edit(tmp_path, select + ctrl("c") + ctrl("v") + ctrl("z"), deck)[0] == [base]
    # nothing copied: paste does nothing
    assert edit(tmp_path, ctrl("v"), deck)[0] == [base]


def test_copy_and_paste_while_typing(tmp_path):
    new_box = ctrl("b")
    typed = edit(tmp_path, new_box + "ab" + ctrl("c") + ctrl("v"), build([[]]))[0]
    assert [o["text"] for o in typed] == ["abab"]                 # the whole box copied, pasted at the caret
    cut = edit(tmp_path, new_box + "ab" + ctrl("x"), build([[]]))[0]
    assert [o["text"] for o in cut] == [""]
    again = edit(tmp_path, new_box + "ab" + ctrl("x") + "c" + ctrl("v"), build([[]]))[0]
    assert [o["text"] for o in again] == ["cab"]


# ------------------------------------------------------------- find and replace
ESC = "\x1f"


def find_deck():
    return build([[dict(text="Budget plan", x=50, y=50), dict(type=RECT, text="other", x=300, y=50)],
                  [dict(text="plan B"), dict(text="Planning ahead", x=40, y=200)],
                  [dict(text="nothing here")]])


def test_find_goes_to_the_next_object_and_wraps(tmp_path):
    keys = ctrl("f") + "plan" + "\n" + ESC + DEL                     # the first match is "Budget plan"
    deck = edit(tmp_path, keys, find_deck())
    assert [o["text"] for o in deck[0]] == ["other"]
    keys = ctrl("f") + "PLAN" + "\n\n\n" + ESC + DEL                   # case does not matter; the third match
    deck = edit(tmp_path, keys, find_deck())
    assert [o["text"] for o in deck[1]] == ["plan B"]
    keys = ctrl("f") + "plan" + "\n" * 4 + ESC + DEL                   # past the last one: round to the first
    assert [o["text"] for o in edit(tmp_path, keys, find_deck())[0]] == ["other"]


def test_nothing_found_changes_nothing(tmp_path):
    keys = ctrl("f") + "zzz" + "\n" + ESC + DEL
    assert edit(tmp_path, keys, find_deck()) == parse(find_deck())


def test_replace_one_by_one_and_all_with_undo(tmp_path):
    keys = ctrl("h") + "plan" + "\t" + "PLAN" + "\n\n" + ESC          # find the first, replace it
    deck = edit(tmp_path, keys, find_deck())
    assert [o["text"] for o in deck[0]] == ["Budget PLAN", "other"]
    assert deck[1][0]["text"] == "plan B"
    keys = ctrl("h") + "plan" + "\t" + "X" + ctrl("a") + ESC
    deck = edit(tmp_path, keys, find_deck())
    assert [[o["text"] for o in slide] for slide in deck] == [["Budget X", "other"], ["X B", "Xning ahead"], ["nothing here"]]
    assert edit(tmp_path, keys + ctrl("z"), find_deck()) == parse(find_deck())        # one undo step


def test_backspace_edits_the_bar_and_the_ribbon_buttons_open_it(ui, tmp_path):  # noqa: F811
    keys = ctrl("f") + "plax" + BACK + "n" + "\n" + ESC + DEL
    assert [o["text"] for o in edit(tmp_path, keys, find_deck())[0]] == ["other"]
    ui.of_ui_set_profile.argtypes = [ctypes.c_int]
    ui.of_ui_set_profile(1)
    ui.of_ui_set_tab(0)
    tab = [(x, 12) for x in range(0, 960, 2) if ui.of_ui_ribbon(None, 960, x, 12) == 0x102][0]
    ui.of_ui_set_tab(2)
    points = [(x, y) for y in range(28, 76, 4) for x in range(0, 960, 2) if ui.of_ui_ribbon(None, 960, x, y) == 114]
    ui.of_ui_set_profile(0)
    ui.of_ui_set_tab(0)
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    find = pointer("", *tab) + RELEASE + pointer("", (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2) + RELEASE
    assert [o["text"] for o in edit(tmp_path, find + "plan" + "\n" + ESC + DEL, find_deck())[0]] == ["other"]
