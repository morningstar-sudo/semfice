"""The status bar and Word's ruler."""
import ctypes
import struct

import pytest

from test_format import build
from test_rich import ribbon  # noqa: F401
from test_ui import ui  # noqa: F401
from test_ui import press
from test_word import run, text

IME, ZOOMIN, ZOOMOUT, PAGES, ZOOM = 11, 27, 28, 31, 0x300
W, H = 800, 600


def hit(ui, x, y=H - 12, pages=1):
    ui.of_ui_pointer(x, y, W, H)
    return ui.of_ui_status(None, W, H, 0, 1, pages)


def test_what_is_where(ui):  # noqa: F811
    row = [hit(ui, x) for x in range(W)]
    order = [h for i, h in enumerate(row) if h and (i == 0 or row[i - 1] != h)]
    assert order == [IME, PAGES, ZOOMOUT, ZOOM, ZOOM + 1, ZOOM + 2, ZOOM + 3, ZOOM + 4, ZOOMIN]
    assert row[10] == IME
    assert all(h == 0 for h in (hit(ui, x, H - 30) for x in range(0, W, 5)))   # above the bar
    assert PAGES not in {hit(ui, x, pages=0) for x in range(0, W, 2)}
    ui.of_ui_pointer(-1, -1, W, H)


# script mode is a 640 x 480 window
BAR = 480 - 12
IME_BUTTON, MINUS, PLUS = (44, BAR), (464, BAR), (584, BAR)


def drag_to(x, y):
    return "\x1e" + chr(x // 8) + chr(y // 4)


def test_the_input_method_button(tmp_path):
    once = press(IME_BUTTON)
    assert text(tmp_path, once + "aa", b"") == "â"               # Telex
    assert text(tmp_path, once * 2 + "a6", b"") == "â"           # VNI
    assert text(tmp_path, once * 3 + "aa", b"") == "aa"


def setup_of(data):
    tail = data[data.find(b"PAGE") + 4:] if b"PAGE" in data else b""
    return struct.unpack("<I", tail[:4])[0] if tail else 0


def test_dragging_a_margin_on_the_ruler(tmp_path, ribbon):  # noqa: F811
    base = build("chữ", [("chữ", 0)])
    # page view at 75%: the left margin is at x 43, the right one at 596
    ready = ribbon(PAGES) + press(MINUS)

    def drag(handle, to):
        code, data = run(tmp_path, ready + press((handle, 88)) + drag_to(to, 88), base, name="m.docf")
        assert code == 0
        return setup_of(data)

    assert drag(40, 0) == 2                  # narrow
    assert drag(40, 96) == 4                 # wide
    assert drag(40, 40) == 0                 # left where it was
    assert drag(592, 632) == 2
    assert drag(592, 540) == 4
    assert drag(320, 0) == 0                 # not on a margin: nothing moves


def test_zoom_buttons_move_the_text(tmp_path, ribbon):  # noqa: F811
    base = b"abcdefghijklmnopqrstuvwxyz"
    where = "\x1d" + chr(200 // 8) + chr((80 + 28) // 4)         # a click in the first line
    at = lambda keys: text(tmp_path, keys + where + "|", base).index("|")
    normal = at("")
    assert at(press(PLUS)) < normal < at(press(MINUS))           # bigger letters, fewer before x
    assert at(press(PLUS) + press(MINUS)) == normal
    assert at(press((574 - 8, BAR))) == at(press(PLUS) * 4)      # the far end of the slider

