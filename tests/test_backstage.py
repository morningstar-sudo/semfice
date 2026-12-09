"""The File tab's panel and its plugin page, in all three programs."""
import ctypes
import os
import subprocess
import zlib

import pytest

from conftest import OUT
from test_gfx import Surface, gfx  # noqa: F401
from test_stage1 import golden
from test_ui import ENTRIES, THEME, entry, press, ui  # noqa: F401
from test_word import ctrl, run, text

ESC = "\x1f"
FILE_TAB = (88, 12)
PLUGINS = 76
TOGGLE = 180 + 24 + 190 + 44          # centre of the first on/off button


def draw(ui, width=800, height=600):
    pixels = (ctypes.c_uint32 * (width * height))()
    surf = Surface(ctypes.addressof(pixels), width, height, width)
    cmds = ui.of_cmd_new()
    ui.of_ui_ribbon(cmds, width, -1, -1)
    ui.of_ui_pointer(-1, -1, width, height)           # nothing highlighted
    ui.of_ui_backstage_draw(cmds, width, height)
    ui.of_gfx_execute(cmds, ctypes.byref(surf), None)
    ui.of_cmd_free(cmds)
    return bytes(pixels)


def click(ui, x, y):
    return ui.of_ui_backstage_click(x, y, 800, 600)


@pytest.fixture
def panel(ui, gfx):  # noqa: F811
    ui.of_ui_backstage_draw.argtypes = [ctypes.c_void_p, ctypes.c_int32, ctypes.c_int32]
    ui.of_ui_set_tab(1)
    yield ui
    ui.of_ui_set_tab(0)
    ui.of_ui_set_theme(0)
    ui.of_ui_pointer(-1, -1, 800, 600)


def test_each_row_gives_its_command_and_goes_back(panel):
    for command in ENTRIES:
        panel.of_ui_set_tab(1)
        if command == PLUGINS:
            continue
        assert click(panel, *entry(command)) == command
        # the theme is changed with the panel still open; the others close it
        assert click(panel, 600, 400) == (0 if command == THEME else -1), command


def test_clicks_elsewhere_do_nothing(panel):
    assert click(panel, 600, 400) == 0
    assert click(panel, 90, 560) == 0
    assert click(panel, 90, 12) == -1                 # the tab row is the ribbon's


@pytest.mark.parametrize("theme", [0, 1])
def test_golden(panel, theme):
    panel.of_ui_set_theme(theme)
    golden(f"backstage{theme}.bin.z", zlib.compress(draw(panel), 9))


def test_the_plugin_page_turns_plugins_off_and_on(tmp_path):
    word = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")

    def listed():
        done = subprocess.run([word, "plugin", "list"], capture_output=True, check=True, timeout=60)
        return done.stdout.decode().split()

    page = press(FILE_TAB) + press(entry(PLUGINS))
    toggle = press((TOGGLE, 26 + 56 + 34 + 10))          # the second plugin
    assert listed() == ["pdf", "enabled", "tools", "enabled"]
    try:
        run(tmp_path, page + toggle)
        assert listed() == ["pdf", "enabled", "tools", "disabled"]
        run(tmp_path, page + toggle)
        assert listed() == ["pdf", "enabled", "tools", "enabled"]
    finally:
        subprocess.run([word, "plugin", "enable", "tools"], check=True, timeout=60)


def test_the_plugin_page_is_drawn(panel):
    before = draw(panel)
    assert click(panel, *entry(PLUGINS)) == 0
    try:
        assert draw(panel) != before
    finally:
        click(panel, *entry(PLUGINS))                    # leave the page


def test_typing_does_not_reach_the_document_behind(tmp_path):
    opened = press(FILE_TAB)
    assert text(tmp_path, "a" + opened + "xyz\x08\r" + ESC + "b", b"") == "ab"
    # a shortcut still works and closes the panel
    assert text(tmp_path, "one" + opened + ctrl("z") + "two", b"") == "two"
    code, _ = run(tmp_path, "pdf" + opened + press(entry(2)), name="x.txt")
    assert code == 0 and (tmp_path / "x.pdf").exists()


@pytest.mark.parametrize("name,suffix", [("slides", "pptf"), ("excel", "excf")])
def test_save_from_the_panel(tmp_path, name, suffix):
    program = os.path.join(OUT, name + (".exe" if os.name == "nt" else ""))
    path, keys = tmp_path / f"n.{suffix}", tmp_path / "k"
    keys.write_bytes((press(FILE_TAB) + "ignored" + ESC).encode())
    subprocess.run([program, "--script", str(keys), str(path)], check=True, timeout=60)
    untouched = path.read_bytes()
    keys.write_bytes(b"")
    subprocess.run([program, "--script", str(keys), str(path)], check=True, timeout=60)
    assert path.read_bytes() == untouched


# ----------------------------------------------------------- recent files
def test_the_recent_list_keeps_six_newest_first_and_is_stored(ui, tmp_path):  # noqa: F811
    import os
    for name in ("recent.txt",):
        pass
    note = lambda p: ui.of_recent_note(p.encode())
    ui.of_recent_note.argtypes = [ctypes.c_char_p]
    ui.of_recent_get.restype = ctypes.c_char_p
    ui.of_recent_get.argtypes = [ctypes.c_int]
    ui.of_recent_count.restype = ctypes.c_int
    for name in "abcdefgh":
        note(f"/tmp/{name}.docf")
    assert ui.of_recent_count() == 6
    assert [ui.of_recent_get(i) for i in range(6)] == [f"/tmp/{n}.docf".encode() for n in "hgfedc"]
    note("/tmp/e.docf")                                              # an old one comes to the front, once
    assert [ui.of_recent_get(i) for i in range(3)] == [b"/tmp/e.docf", b"/tmp/h.docf", b"/tmp/g.docf"]
    assert ui.of_recent_count() == 6
    note("")                                                         # nothing is nothing
    assert ui.of_recent_count() == 6
    assert ui.of_recent_get(6) is None
    if os.name == "nt":                                              # (a library on Linux has no environment to find the folder in)
        stored = open(os.path.join(os.environ["SEMFICE_CONFIG_DIR"], "recent.txt")).read().split()
        assert stored == [ui.of_recent_get(i).decode() for i in range(6)]


def test_a_click_on_a_recent_file_is_reported(ui):  # noqa: F811
    ui.of_ui_set_tab(1)
    try:
        # the rows are 28 high from TAB_H + 44, at x 204 and more
        for row in (0, 2):
            code = ui.of_ui_backstage_click(220, 28 + 44 + 28 * row + 12, 800, 600)
            ui.of_ui_set_tab(1)
            assert code == 0x400 + row
    finally:
        ui.of_ui_set_tab(0)
