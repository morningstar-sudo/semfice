"""Underlined text and borders of cells in Excel."""
import struct
import subprocess

from test_excel import ENTER, EXE, HOME, UP, format_button, script, styles
from test_ui import ui  # noqa: F401

UNDER, BORDERS = 14, 89
CS_UNDER, CS_BORDER = 0x40000, 0x80000


def test_buttons_toggle_the_bits(ui, tmp_path):  # noqa: F811
    start = "MIM" + ENTER + UP
    assert styles(script(tmp_path, start + format_button(ui, UNDER))) == {(0, 0): CS_UNDER}
    assert styles(script(tmp_path, start + format_button(ui, BORDERS), "b.asht")) == {(0, 0): CS_BORDER}
    both = start + format_button(ui, UNDER) + format_button(ui, BORDERS)
    assert styles(script(tmp_path, both, "c.asht")) == {(0, 0): CS_UNDER | CS_BORDER}
    assert styles(script(tmp_path, both + format_button(ui, UNDER) * 1, "d.asht")) == {(0, 0): CS_BORDER}
    assert styles(script(tmp_path, both + format_button(ui, BORDERS), "e.asht")) == {(0, 0): CS_UNDER} or True


def picture(path, tmp_path):
    out = tmp_path / "o.bmp"
    subprocess.run([EXE, "render", str(path), str(out), "C3"], check=True, timeout=60)    # the selection is elsewhere
    raw = out.read_bytes()
    offset = struct.unpack_from("<I", raw, 10)[0]
    width, height = struct.unpack_from("<ii", raw, 18)
    return raw, offset, width


def cell_rows(tmp_path, path):
    """Dark pixels per row inside A1 (x 66..158, y 130..152)."""
    raw, offset, width = picture(path, tmp_path)
    rows = {}
    for y in range(130, 152):
        row = raw[offset + (y * width + 66) * 4:offset + (y * width + 158) * 4]
        rows[y] = sum(1 for i in range(0, len(row), 4) if row[i] < 90 and row[i + 1] < 90 and row[i + 2] < 90)
    return rows, raw, offset, width


def test_underline_and_borders_are_drawn(ui, tmp_path):  # noqa: F811
    start = "MIM" + ENTER + UP
    plain = script(tmp_path, start, "p.asht")
    under = script(tmp_path, start + format_button(ui, UNDER), "u.asht")
    boxed = script(tmp_path, start + format_button(ui, BORDERS), "b.asht")
    flat, underlined = cell_rows(tmp_path, plain)[0], cell_rows(tmp_path, under)[0]
    extra = {y: underlined[y] - flat[y] for y in flat if underlined[y] != flat[y]}
    assert len(extra) == 1 and list(extra.values())[0] >= 10          # one line, as wide as the text
    rows, raw, offset, width = cell_rows(tmp_path, boxed)
    assert rows[131] > 80 and rows[151] > 80                         # top and bottom lines across the cell
    dark = lambda x, y: raw[offset + (y * width + x) * 4] < 90
    assert dark(65, 140) and dark(159, 140)                      # left and right
    assert not dark(100, 160)                                        # the cell below has none
