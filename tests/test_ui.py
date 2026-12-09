import ctypes
import os

import pytest

from conftest import ROOT
from test_gfx import Surface, gfx  # noqa: F401
from test_word import run, text

SAVE, EXPORT, UNDO, REDO, CUT, COPY, PASTE, FIND, REPLACE, THEME, IME = range(1, 12)
BOLD, ITALIC, UNDERLINE, GROW, SHRINK = range(12, 17)
TAB = 0x100
RIBBON = 80


ENTRIES = (17, 18, SAVE, 19, EXPORT, 76, THEME)   # the backstage panel, top down


def entry(command):
    """Where the File tab's panel shows a command."""
    return 90, 34 + 34 * ENTRIES.index(command) + 17


@pytest.fixture(scope="module")
def ui(lib):
    p, i = ctypes.c_void_p, ctypes.c_int32
    lib.of_text_set_font.argtypes = [p, ctypes.c_size_t]
    lib.of_ui_ribbon.argtypes = [p, i, i, i]
    lib.of_ui_set_tab.argtypes = [i]
    lib.of_ui_set_theme.argtypes = [i]
    lib.of_ui_token.restype = ctypes.c_uint32
    with open(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"), "rb") as fh:
        data = fh.read()
    buf = ctypes.create_string_buffer(data, len(data))
    lib.of_text_set_font(buf, len(data))
    yield lib
    lib.of_ui_set_tab(0)
    lib.of_ui_set_theme(0)
    lib.of_text_set_font(None, 0)


def buttons(lib, width=800):
    """Centre of every clickable thing, found by probing like a user would."""
    found = {}
    for y in range(2, RIBBON, 4):
        for x in range(2, width, 2):
            hit = lib.of_ui_ribbon(None, width, x, y)
            if hit:
                found.setdefault(hit, []).append((x, y))
    def centre(points):
        xs, ys = [x for x, _ in points], [y for _, y in points]
        return (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2

    return {hit: centre(points) for hit, points in found.items()}


def test_each_tab_offers_its_commands(ui):
    tabs = {TAB, TAB + 1, TAB + 2, TAB + 3, SAVE, UNDO, REDO}   # and the quick toolbar
    ui.of_ui_set_tab(0)
    assert set(buttons(ui)) == tabs | {CUT, COPY, PASTE, FIND, REPLACE,
                                       BOLD, ITALIC, UNDERLINE, GROW, SHRINK, 63, 77, 81, 90, 109}   # serif, highlight, picture, size list, table
    ui.of_ui_set_tab(1)
    assert set(buttons(ui)) == tabs                            # the backstage is its own panel
    ui.of_ui_set_tab(2)
    assert set(buttons(ui)) == tabs | {THEME, IME, 27, 28, 31, 72, 73, 74, 75, 124, 125, 126}
    ui.of_ui_set_tab(3)
    assert set(buttons(ui)) == tabs | {20, 21, 22, 23, 24, 25, 26, 29, 30} | set(range(32, 40))
    ui.of_ui_set_tab(0)


def test_everything_fits_in_the_default_window(ui):
    ui.of_ui_set_tab(0)
    right = lambda: max(x for hit, (x, _) in buttons(ui, 2000).items() if hit not in (SAVE, UNDO, REDO))
    assert right() < 640
    for tab in range(4):                                  # the window opens 800 wide
        ui.of_ui_set_tab(tab)
        assert right() < 790, tab
    ui.of_ui_set_tab(0)


@pytest.mark.parametrize("theme", [0, 1])
def test_ribbon_is_drawn_with_theme_colours(ui, gfx, theme):  # noqa: F811
    ui.of_ui_set_theme(theme)
    pixels = (ctypes.c_uint32 * (800 * RIBBON))()
    surf = Surface(ctypes.addressof(pixels), 800, RIBBON, 800)
    cmds = ui.of_cmd_new()
    ui.of_ui_ribbon(cmds, 800, -1, -1)
    ui.of_gfx_execute(cmds, ctypes.byref(surf), None)
    ui.of_cmd_free(cmds)
    token = lambda i: ui.of_ui_token(i) & 0xFFFFFF
    assert pixels[2 * 800 + 790] == token(11)          # tab strip
    assert pixels[50 * 800 + 790] == token(4)          # panel
    assert len(set(pixels)) > 8                        # labels were drawn
    ui.of_ui_set_theme(0)


def press(point):
    x, y = point
    assert x < 1024 and y < 512            # one script byte each
    return "\x1d" + chr(x // 8) + chr(y // 4)


def test_clicking_buttons_runs_commands(ui, tmp_path):
    ui.of_ui_set_tab(0)
    at = buttons(ui, 640)                              # script mode is 640 wide
    assert text(tmp_path, "one two" + press(at[UNDO]), b"") == "one "
    assert text(tmp_path, "one two" + press(at[UNDO]) + press(at[REDO]), b"") == "one two"
    select = "\x1c\x02" * 2
    assert text(tmp_path, select + press(at[CUT]) + "\x06" + press(at[PASTE]), b"abcd") == "cdab"
    code, _ = run(tmp_path, "pdf" + press(at[TAB + 1]) + press(entry(EXPORT)), name="r.txt")
    assert code == 0 and (tmp_path / "r.pdf").read_bytes().startswith(b"%PDF-")
    # switching tab then pressing the input method button turns Telex on
    ui.of_ui_set_tab(2)
    view = buttons(ui, 640)
    ui.of_ui_set_tab(0)
    assert text(tmp_path, press(at[TAB + 2]) + press(view[IME]) + "aa", b"") == "â"


def test_the_quick_toolbar_is_on_every_tab_and_names_itself(ui, gfx):  # noqa: F811
    places = set()
    for tab in range(4):
        ui.of_ui_set_tab(tab)
        row = {ui.of_ui_ribbon(None, 800, x, 12): x for x in range(800 - 78, 800)}
        places.add((row[SAVE], row[UNDO], row[REDO]))
    ui.of_ui_set_tab(0)
    assert len(places) == 1
    (save, undo, redo), = places
    assert 700 < save < undo < redo < 800

    def draw(x, y):
        pixels = (ctypes.c_uint32 * (800 * RIBBON))()
        surf = Surface(ctypes.addressof(pixels), 800, RIBBON, 800)
        cmds = ui.of_cmd_new()
        ui.of_ui_ribbon(cmds, 800, x, y)
        ui.of_gfx_execute(cmds, ctypes.byref(surf), None)
        ui.of_cmd_free(cmds)
        return list(pixels)

    calm, over = draw(-1, -1), draw(undo, 12)
    changed = [(k % 800, k // 800) for k in range(len(calm)) if calm[k] != over[k]]
    assert all(y < 26 for _, y in changed)
    assert min(x for x, _ in changed) < save - 30         # its name, beside the toolbar


def test_the_slide_tabs_fit_the_default_window(ui):
    ui.of_ui_set_profile.argtypes = [ctypes.c_int]
    ui.of_ui_set_profile(1)
    try:
        for tab in range(4):                              # slides open 800 wide
            ui.of_ui_set_tab(tab)
            hits = buttons(ui, 2000)
            right = max(x for hit, (x, _) in hits.items() if hit not in (SAVE, UNDO, REDO))
            assert right < 790, tab
    finally:
        ui.of_ui_set_profile(0)
        ui.of_ui_set_tab(0)
