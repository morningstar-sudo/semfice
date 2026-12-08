"""MVP matrix, stage 1 (see docs/MVP_TESTS.md).

T1.2 grapheme conformance: test_grapheme.py.
"""
import ctypes
import os
import random
import threading

import pytest

from conftest import ROOT
from test_gfx import Surface, gfx  # noqa: F401
from test_ui import buttons, ui  # noqa: F401


@pytest.mark.skip(reason="T1.1 not implemented: there is no AVX2 path or CPUID dispatch yet")
def test_t1_1_simd_dispatch():
    pass


@pytest.mark.skip(reason="T1.3 not implemented: line breaking is at spaces, not UAX #14")
def test_t1_3_uax14_line_breaking():
    pass


@pytest.mark.parametrize("method,keys,want", [
    (1, "tieesng vieetj", "tiếng việt"),
    (2, "tie61ng vie65t", "tiếng việt"),
    (1, "tooi", "tôi"),
    (1, "toofi", "tồi"),
])
def test_t1_4_telex_and_vni(lib, method, keys, want):
    lib.of_ime_compose.restype = ctypes.c_size_t
    lib.of_ime_compose.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_void_p]
    words = []
    for word in keys.split():
        out = ctypes.create_string_buffer(len(word) * 4 + 4)
        n = lib.of_ime_compose(word.encode(), len(word), method, out)
        words.append(out.raw[:n].decode())
    assert " ".join(words) == want


@pytest.fixture
def pool(lib):
    lib.of_intern.restype = ctypes.c_uint32
    lib.of_intern.argtypes = [ctypes.c_char_p, ctypes.c_size_t]
    lib.of_intern_get.restype = ctypes.c_void_p
    lib.of_intern_get.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_size_t)]
    return lib


def lookup(pool, number):
    length = ctypes.c_size_t()
    address = pool.of_intern_get(number, ctypes.byref(length))
    return ctypes.string_at(address, length.value) if address else None


def test_t1_5_string_interning(pool):
    rng = random.Random(15)
    words = [f"từ-{rng.randrange(20000)}".encode() for _ in range(50_000)] + [b"", b"a\0b", b"x" * 70000]
    ids = {}
    for word in words:
        number = pool.of_intern(word, len(word))
        assert number and ids.setdefault(word, number) == number
    assert len(set(ids.values())) == len(ids)            # different text, different id
    for word, number in list(ids.items())[::37] + [(b"x" * 70000, ids[b"x" * 70000])]:
        assert lookup(pool, number) == word
    assert lookup(pool, 0) is None and lookup(pool, 10**9) is None


def test_t1_5_interning_from_several_threads(pool):
    seen = [dict() for _ in range(4)]

    def worker(out):
        for i in range(3000):
            word = f"shared-{i % 500}".encode()
            out[word] = pool.of_intern(word, len(word))

    threads = [threading.Thread(target=worker, args=(s,)) for s in seen]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert seen[0] == seen[1] == seen[2] == seen[3]


def image(lib, width, height, paint):
    pixels = (ctypes.c_uint32 * (width * height))()
    surface = Surface(ctypes.addressof(pixels), width, height, width)
    commands = lib.of_cmd_new()
    paint(commands)
    lib.of_gfx_execute(commands, ctypes.byref(surface), None)
    lib.of_cmd_free(commands)
    return bytes(pixels)


def golden(name, data):
    path = os.path.join(ROOT, "tests", "golden", name)
    if os.environ.get("SEMFICE_UPDATE_GOLDEN"):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as fh:
            fh.write(data)
    with open(path, "rb") as fh:
        assert fh.read() == data, name


def test_t1_6_rasteriser_golden(gfx, ui):  # noqa: F811
    """Text, ellipses, clipping and alpha: identical on both systems.
    (Bezier curves are only exercised through glyphs: no path command yet.)"""
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    ui.of_cmd_ellipse.argtypes = [p, i, i, i, i, u]
    ui.of_cmd_font_size.argtypes = [p, i]
    ui.of_cmd_text.argtypes = [p, i, i, ctypes.c_char_p, ctypes.c_size_t, u]
    text = "Tiếng Việt: ắằẳẵặ ỨỪỬỮỰ".encode()

    def paint(c):
        ui.of_cmd_rect(c, 0, 0, 240, 100, 0xFFFFFFFF)
        ui.of_cmd_ellipse(c, 10, 10, 90, 60, 0xFF2B579A)
        ui.of_cmd_ellipse(c, 50, 30, 90, 60, 0x80C00000)
        ui.of_cmd_clip_push(c, 0, 0, 200, 100)
        ui.of_cmd_font_size(c, 17)
        ui.of_cmd_text(c, 12, 60, text, len(text), 0xFF000000)
        ui.of_cmd_clip_pop(c)

    golden("raster.bin", image(ui, 240, 100, paint))


@pytest.mark.parametrize("theme", [0, 1])
def test_t1_7_ribbon_golden_and_hover(gfx, ui, theme):  # noqa: F811
    ui.of_ui_set_theme(theme)
    ui.of_ui_set_tab(0)
    try:
        calm = image(ui, 800, 80, lambda c: ui.of_ui_ribbon(c, 800, -1, -1))
        golden(f"ribbon{theme}.bin", calm)
        x, y = buttons(ui, 800)[3]                         # the Undo button
        hover = image(ui, 800, 80, lambda c: ui.of_ui_ribbon(c, 800, x, y))
        changed = [(k // 4 % 800, k // 4 // 800) for k in range(len(calm)) if calm[k] != hover[k]]
        assert changed
        # only the hovered button is repainted differently
        assert max(a for a, _ in changed) - min(a for a, _ in changed) < 70
        assert all(30 <= b <= 62 for _, b in changed)
    finally:
        ui.of_ui_set_theme(0)
