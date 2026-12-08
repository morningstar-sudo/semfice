import ctypes
import os
import shutil
import struct
import subprocess

import pytest

from conftest import OUT, ROOT
from test_gfx import Surface, gfx  # noqa: F401  (fixture)
from test_window import EXE, needs_display

FONT = os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf")


@pytest.fixture
def text(gfx):  # noqa: F811
    p, i, u, n = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32, ctypes.c_size_t
    gfx.of_text_set_font.argtypes = [p, n]
    gfx.of_text_measure.argtypes = [ctypes.c_char_p, n, i]
    gfx.of_cmd_font_size.argtypes = [p, i]
    gfx.of_cmd_text.argtypes = [p, i, i, ctypes.c_char_p, n, u]
    gfx.of_font_open.restype, gfx.of_font_open.argtypes = p, [p, n]
    gfx.of_font_glyph_index.argtypes = [p, i]
    gfx.of_font_advance.argtypes = [p, i]
    gfx.of_font_render.restype, gfx.of_font_render.argtypes = p, [p, i, i]
    with open(FONT, "rb") as fh:
        data = fh.read()
    buf = ctypes.create_string_buffer(data, len(data))
    assert gfx.of_text_set_font(buf, len(data)) == 1
    font = gfx.of_font_open(buf, len(data))
    yield gfx, font
    gfx.of_text_set_font(None, 0)
    gfx.of_heap_free(font)


def draw(lib, w, h, x, y, s, size, colour, clip=None):
    pixels = (ctypes.c_uint32 * (w * h))(*([0x203040] * (w * h)))
    surf = Surface(ctypes.addressof(pixels), w, h, w)
    cmds = lib.of_cmd_new()
    if clip:
        lib.of_cmd_clip_push(cmds, *clip)
    lib.of_cmd_font_size(cmds, size)
    raw = s.encode()
    lib.of_cmd_text(cmds, x, y, raw, len(raw), colour)
    lib.of_gfx_execute(cmds, ctypes.byref(surf), None)
    lib.of_cmd_free(cmds)
    return list(pixels)


def model(lib, font, w, h, x, y, s, size, colour, clip=None):
    out = [0x203040] * (w * h)
    cx0, cy0, cx1, cy1 = 0, 0, w, h
    if clip:
        cx0, cy0 = max(0, clip[0]), max(0, clip[1])
        cx1, cy1 = min(w, clip[0] + clip[2]), min(h, clip[1] + clip[3])
    pen = x
    for ch in s:
        gid = lib.of_font_glyph_index(font, ord(ch))
        bmp = lib.of_font_render(font, gid, size)
        bw, bh, left, top = struct.unpack("<iiii", ctypes.string_at(bmp, 16))
        cover = ctypes.string_at(bmp + 16, bw * bh)
        lib.of_heap_free(bmp)
        for row in range(bh):
            for col in range(bw):
                px, py = pen + left + col, y - top + row
                if not (cx0 <= px < cx1 and cy0 <= py < cy1):
                    continue
                a = (cover[row * bw + col] * (colour >> 24) + 127) // 255
                if not a:
                    continue
                dst, new = out[py * w + px], 0
                for shift in (0, 8, 16):
                    src, d = (colour >> shift) & 255, (dst >> shift) & 255
                    new |= ((src * a + d * (255 - a) + 127) // 255) << shift
                out[py * w + px] = new
        pen += (lib.of_font_advance(font, gid) * size + 500) // 1000
    return out


@pytest.mark.parametrize("args", [
    (120, 30, 2, 22, "Tiếng Việt", 18, 0xFFFFFFFF),
    (60, 24, -7, 18, "Xin chào", 20, 0xFFE0A030),
    (60, 24, 30, 5, "gjy|", 22, 0x80FF0000),
    (80, 40, 4, 30, "Ắặ đ", 28, 0xFF00FF00, (10, 8, 30, 14)),
])
def test_text_matches_reference(text, args):
    lib, font = text
    assert draw(lib, *args) == model(lib, font, *args)


def test_measure_and_cache_flush(text):
    lib, font = text
    s = "Đoạn văn".encode()
    expected = sum((lib.of_font_advance(font, lib.of_font_glyph_index(font, ord(c))) * 17 + 500) // 1000
                   for c in s.decode())
    assert lib.of_text_measure(s, len(s), 17) == expected
    # far more distinct (glyph, size) pairs than the cache holds
    alphabet = "".join(chr(c) for c in range(0x21, 0x250))
    for size in range(8, 14):
        draw(lib, 16, 16, 0, 12, alphabet, size, 0xFFFFFFFF)
    assert draw(lib, 40, 20, 1, 15, "Ab", 14, 0xFFFFFFFF) == model(lib, font, 40, 20, 1, 15, "Ab", 14, 0xFFFFFFFF)


def test_without_a_font_nothing_is_drawn(text):
    lib, _ = text
    lib.of_text_set_font(None, 0)
    assert set(draw(lib, 20, 20, 0, 15, "abc", 14, 0xFFFFFFFF)) == {0x203040}
    assert lib.of_text_measure(b"abc", 3, 14) == 0


@needs_display
def test_app_still_runs_when_assets_are_missing(tmp_path):
    lonely = tmp_path / os.path.basename(EXE)
    shutil.copy(EXE, lonely)
    p = subprocess.run([str(lonely), "selftest"], cwd=tmp_path, timeout=30)
    assert p.returncode == 5          # all checks passed except the text one


@needs_display
def test_assets_are_found_through_a_symlink(tmp_path):
    link = tmp_path / ("linked.exe" if os.name == "nt" else "linked")
    try:
        os.symlink(EXE, link)
    except OSError:
        pytest.skip("symbolic links need extra rights on this system")
    p = subprocess.run([str(link), "selftest"], cwd=tmp_path, timeout=30)
    assert p.returncode == 0          # 5 would mean the font was not found


def test_unused_modules_are_not_linked_into_apps():
    name = "crashtest.exe" if os.name == "nt" else "crashtest"
    demo = "demo.exe" if os.name == "nt" else "demo"
    assert os.path.getsize(os.path.join(OUT, name)) < os.path.getsize(os.path.join(OUT, demo))
