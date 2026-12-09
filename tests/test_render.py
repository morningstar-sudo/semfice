"""What the word window actually looks like, rendered without a display."""
import os
import struct

import pytest

from test_cli import cli
from test_format import build

PALETTE = [None, 0xC00000, 0xE36C09, 0x00803C, 0x1F6FC4, 0x7030A0, 0x7F7F7F, 0xB58900]
TOP, BOTTOM = 80, 576                       # document area of the 800x600 window


def render(tmp_path, runs, name="r.adoc", view=("--flow",)):
    source = tmp_path / name
    source.write_bytes(build("".join(t for t, _ in runs), runs))
    p = cli(tmp_path, "render", source, tmp_path / "r.bmp", *view)
    assert p.returncode == 0, p.stderr
    data = (tmp_path / "r.bmp").read_bytes()
    assert data[:2] == b"BM" and struct.unpack_from("<ii", data, 18) == (800, -600)
    return [v & 0xFFFFFF for v in struct.unpack_from("<480000I", data, 54)]


def where(pixels, colour):
    return [(i % 800, i // 800) for i, v in enumerate(pixels)
            if v == colour and TOP <= i // 800 < BOTTOM]


@pytest.mark.parametrize("index", range(1, 8))
def test_coloured_text_is_drawn_in_its_colour(tmp_path, index):
    plain = render(tmp_path, [("Chữ có màu IIII", 0)])
    tinted = render(tmp_path, [("Chữ có màu IIII", index << 8)])
    assert len(where(tinted, PALETTE[index])) > 40
    assert not where(plain, PALETTE[index])
    # the same glyph shapes: only the ink differs
    ink = lambda px: {(i % 800, i // 800) for i, v in enumerate(px) if v != 0xFFFFFF and TOP <= i // 800 < BOTTOM}
    assert ink(plain) == ink(tinted)


def test_underline_is_exactly_as_wide_as_its_text(tmp_path):
    for colour in (0, 1):
        pixels = render(tmp_path, [("ab ", 0), ("gạch", 4 | (colour << 8)), (" cd", 0)])
        ink = PALETTE[colour] or 0x1E1E1E
        rows = {}
        for x, y in where(pixels, ink):
            rows.setdefault(y, []).append(x)
        longest = max(len(v) for v in rows.values())
        assert 25 < longest < 80, longest
        assert max(max(v) for v in rows.values()) < 200


def test_list_markers_and_indent(tmp_path):
    plain = render(tmp_path, [("một", 0)])
    bullet = render(tmp_path, [("một", 1 << 11)])
    number = render(tmp_path, [("một", 2 << 11)])
    first_ink = lambda px: min(x for x, y in where(px, 0x1E1E1E))
    assert first_ink(plain) < 40
    assert 28 <= first_ink(bullet) < 40            # the marker, left of the text
    assert any(x >= 54 for x, _ in where(bullet, 0x1E1E1E))
    assert bullet != number


GOLDEN = os.path.join(os.path.dirname(__file__), "golden", "word.bmp")
SCENE = [("Tiêu đề đậm lớn\n", 1 | (2 << 3) | (1 << 6)), ("Thường, ", 0), ("nghiêng, ", 2),
         ("gạch chân, ", 4), ("đỏ.\n", 1 << 8), ("Mục một\nMục hai\n", 1 << 11),
         ("Bước một\nBước hai", 2 << 11)]


def test_golden_image(tmp_path):
    """Both operating systems must produce exactly the committed picture.

    After an intended change of appearance, regenerate it with
    SEMFICE_UPDATE_GOLDEN=1 and look at the new image before committing it.
    """
    render(tmp_path, SCENE, view=())                    # as the window opens
    got = (tmp_path / "r.bmp").read_bytes()
    if os.environ.get("SEMFICE_UPDATE_GOLDEN"):
        os.makedirs(os.path.dirname(GOLDEN), exist_ok=True)
        with open(GOLDEN, "wb") as fh:
            fh.write(got)
    with open(GOLDEN, "rb") as fh:
        want = fh.read()
    different = sum(a != b for a, b in zip(got, want))
    assert len(got) == len(want) and different == 0, f"{different} bytes differ"
