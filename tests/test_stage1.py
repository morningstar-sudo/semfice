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


def test_t1_1_sse2_and_avx2_blend_identically(gfx):  # noqa: F811
    gfx.of_cpu_force_simd.argtypes = [ctypes.c_int]
    if gfx.of_cpu_force_simd(2) != 2:
        gfx.of_cpu_force_simd(0)
        pytest.skip("this processor has no AVX2")
    rng = random.Random(11)
    width, height = 1920, 1080
    background = (ctypes.c_uint32 * (width * height))()
    ctypes.memmove(background, rng.randbytes(width * height * 4), width * height * 4)
    # a full frame plus odd widths and offsets, which exercise the tail
    layers = [(0, 0, width, height, 0x80C04020), (3, 5, 1001, 17, 0x01FFFFFF), (7, 40, 5, 900, 0xFE010203)]
    layers += [(rng.randrange(0, 1800), rng.randrange(0, 1000), rng.randrange(1, 40), rng.randrange(1, 40),
                rng.randrange(1 << 32)) for _ in range(200)]

    def paint(level):
        assert gfx.of_cpu_force_simd(level) == level
        pixels = (ctypes.c_uint32 * (width * height))()
        ctypes.memmove(pixels, background, width * height * 4)
        surface = Surface(ctypes.addressof(pixels), width, height, width)
        commands = gfx.of_cmd_new()
        for layer in layers:
            gfx.of_cmd_rect(commands, *layer)
        gfx.of_gfx_execute(commands, ctypes.byref(surface), None)
        gfx.of_cmd_free(commands)
        return bytes(pixels)

    try:
        assert paint(1) == paint(2)
    finally:
        gfx.of_cpu_force_simd(0)


@pytest.fixture
def breaker(lib):
    p, n = ctypes.c_void_p, ctypes.c_size_t
    lib.of_linebreak_set_table.argtypes = [p, n]
    lib.of_linebreak.argtypes = [ctypes.c_char_p, n, p]
    with open(os.path.join(ROOT, "assets", "unicode", "linebreak.bin"), "rb") as fh:
        data = fh.read()
    table = ctypes.create_string_buffer(data, len(data))
    assert lib.of_linebreak_set_table(table, len(data)) == 1
    yield lib
    lib.of_linebreak_set_table(None, 0)


def breaks(lib, text):
    """Character indexes before which a line may start (including the end)."""
    raw = text.encode()
    out = ctypes.create_string_buffer(len(raw) + 1)
    lib.of_linebreak(raw, len(raw), out)
    allowed, at = [], 0
    for index, ch in enumerate(text + "\0"):
        if out.raw[at]:
            allowed.append(index)
        at += len(ch.encode())
    return allowed


def test_t1_3_uax14_conformance(breaker):
    total, failures = 0, []
    with open(os.path.join(ROOT, "tests", "data", "LineBreakTest.txt"), encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#")[0].split()
            if not line:
                continue
            chars = [int(t, 16) for t in line if t not in "×÷"]
            if any(0xD800 <= c <= 0xDFFF for c in chars):
                continue
            marks = [t for t in line if t in "×÷"]
            want = [i for i, mark in enumerate(marks) if mark == "÷"]
            total += 1
            got = breaks(breaker, "".join(map(chr, chars)))
            if got != want:
                failures.append((" ".join(line), got, want))
    assert total > 7000
    assert not failures, f"{len(failures)} of {total}: {failures[:5]}"


def test_t1_3_vietnamese_punctuation(breaker):
    text = "Anh nói: “Đường rất khó” (thật vậy), v.v. 1.234,5 đ - xong!"
    starts = {text[i] for i in breaks(breaker, text) if i < len(text)}
    assert not starts & set(",.:!)”")                   # never at a line start
    assert "(" in starts and "“" in starts
    assert breaks(breaker, "1.234,5") == [7]


def test_t1_3_without_a_table_only_spaces_break(breaker):
    breaker.of_linebreak_set_table(None, 0)
    assert breaks(breaker, "ab-cd ef\ngh") == [6, 9, 11]


def test_t1_3_damaged_tables_are_rejected(breaker):
    with open(os.path.join(ROOT, "assets", "unicode", "linebreak.bin"), "rb") as fh:
        data = fh.read()
    for bad in (data[:50], b"SFU1" + data[4:], data[:8] + b"\xff\xff" + data[10:], data[:-1]):
        buf = ctypes.create_string_buffer(bad, len(bad))
        assert breaker.of_linebreak_set_table(buf, len(bad)) == 0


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
    """Vietnamese text, ellipses, Bezier curves, rounded corners, clipping and
    alpha: identical on both systems."""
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
        quad = (ctypes.c_int32 * 6)(10, 95, 120, 20, 230, 95)
        ui.of_cmd_bezier(c, quad, 3, 0xA000803C, 5)
        cubic = (ctypes.c_int32 * 8)(130, 10, 260, 10, 100, 90, 236, 70)
        ui.of_cmd_bezier(c, cubic, 4, 0xFFE36C09, 2)
        ui.of_cmd_round_rect(c, (ctypes.c_int32 * 4)(160, 25, 60, 30), 0x802B579A, 10)

    ui.of_cmd_bezier.argtypes = [p, p, i, u, i]
    ui.of_cmd_round_rect.argtypes = [p, p, u, i]
    golden("raster.bin", image(ui, 240, 100, paint))


@pytest.mark.parametrize("theme", [0, 1])
def test_t1_7_ribbon_golden_and_hover(gfx, ui, theme):  # noqa: F811
    ui.of_ui_set_theme(theme)
    ui.of_ui_set_tab(0)
    try:
        calm = image(ui, 800, 80, lambda c: ui.of_ui_ribbon(c, 800, -1, -1))
        golden(f"ribbon{theme}.bin", calm)
        x, y = buttons(ui, 800)[7]                         # the Paste button
        hover = image(ui, 800, 80, lambda c: ui.of_ui_ribbon(c, 800, x, y))
        changed = [(k // 4 % 800, k // 4 // 800) for k in range(len(calm)) if calm[k] != hover[k]]
        assert changed
        # only the hovered button is repainted differently
        assert max(a for a, _ in changed) - min(a for a, _ in changed) < 70
        assert all(30 <= b <= 62 for _, b in changed)
    finally:
        ui.of_ui_set_theme(0)
