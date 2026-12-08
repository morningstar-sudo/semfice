"""Compare the assembly TrueType reader and rasteriser with fontTools."""
import ctypes
import os
import struct

import pytest

pytest.importorskip("fontTools")
from fontTools.pens.basePen import BasePen  # noqa: E402
from fontTools.ttLib import TTFont  # noqa: E402

from conftest import ROOT  # noqa: E402

PATH = os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf")
SAMPLE = "AaBgQxz01@&%.,;éđĐươ ắằẳẵặỆỮỵΩЖ"


@pytest.fixture(scope="module")
def ref():
    return TTFont(PATH)


@pytest.fixture(scope="module")
def font(lib):
    p, i = ctypes.c_void_p, ctypes.c_int32
    lib.of_font_open.restype, lib.of_font_open.argtypes = p, [p, ctypes.c_size_t]
    lib.of_font_glyph_index.argtypes = [p, i]
    lib.of_font_advance.argtypes = [p, i]
    lib.of_font_render.restype, lib.of_font_render.argtypes = p, [p, i, i]
    with open(PATH, "rb") as fh:
        data = fh.read()
    buf = ctypes.create_string_buffer(data, len(data))
    handle = lib.of_font_open(buf, len(data))
    assert handle
    return lib, handle, buf


def test_character_map_matches(font, ref):
    lib, f, _ = font
    cmap = ref.getBestCmap()
    for cp in list(range(0, 0x3000)) + [0xFB00, 0xFFFD, 0x1F600, 0x10FFFF]:
        expected = ref.getGlyphID(cmap[cp]) if cp in cmap else 0
        assert lib.of_font_glyph_index(f, cp) == expected, hex(cp)


def test_advances_match(font, ref):
    lib, f, _ = font
    order = ref.getGlyphOrder()
    metrics = ref["hmtx"].metrics
    for gid in range(0, len(order), 7):
        assert lib.of_font_advance(f, gid) == metrics[order[gid]][0]


class Flatten(BasePen):
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.edges, self.cur, self.start = [], None, None

    def _moveTo(self, p):
        self.cur = self.start = p

    def _lineTo(self, p):
        self.edges.append((self.cur, p))
        self.cur = p

    def _qCurveToOne(self, c, p):
        a = self.cur
        for i in range(1, 25):
            t = i / 24
            u = 1 - t
            self._lineTo((u * u * a[0] + 2 * u * t * c[0] + t * t * p[0],
                          u * u * a[1] + 2 * u * t * c[1] + t * t * p[1]))

    def _closePath(self):
        if self.cur != self.start:
            self._lineTo(self.start)


def reference_coverage(edges, scale, left, top, w, h, sub=8):
    """Non-zero winding, supersampled."""
    out = [0] * (w * h)
    for row in range(h):
        counts = [0] * w
        for sy in range(sub):
            y = (top - row - (sy + 0.5) / sub) / scale
            xs = []
            for (x0, y0), (x1, y1) in edges:
                if (y0 <= y < y1) or (y1 <= y < y0):
                    x = x0 + (y - y0) * (x1 - x0) / (y1 - y0)
                    xs.append((x * scale - left, 1 if y1 > y0 else -1))
            xs.sort()
            wind = 0
            for (x, d), nxt in zip(xs, xs[1:] + [(None, 0)]):
                wind += d
                if wind and nxt[0] is not None:
                    a, b = max(0, int(x * sub + 0.5)), min(w * sub, int(nxt[0] * sub + 0.5))
                    for k in range(a, b):
                        counts[k // sub] += 1
        for col in range(w):
            out[row * w + col] = counts[col] * 255 / (sub * sub)
    return out


@pytest.mark.parametrize("size", [11, 16, 40])
def test_rasteriser_matches_supersampling(font, ref, size):
    lib, f, _ = font
    glyphs = ref.getGlyphSet()
    cmap = ref.getBestCmap()
    scale = size / ref["head"].unitsPerEm
    for ch in SAMPLE:
        name = cmap[ord(ch)]
        bmp = lib.of_font_render(f, ref.getGlyphID(name), size)
        assert bmp
        w, h, left, top = struct.unpack("<iiii", ctypes.string_at(bmp, 16))
        if ch == " ":
            assert (w, h) == (0, 0)
            lib.of_heap_free(bmp)
            continue
        got = ctypes.string_at(bmp + 16, w * h)
        lib.of_heap_free(bmp)
        pen = Flatten(glyphs)
        glyphs[name].draw(pen)
        want = reference_coverage(pen.edges, scale, left, top, w, h)
        ink = sum(want)
        assert ink > 0, ch
        diff = [abs(a - b) for a, b in zip(got, want)]
        assert sum(diff) / len(diff) < 6, (ch, size, sum(diff) / len(diff))
        assert abs(sum(got) - ink) / ink < 0.06, (ch, size)
        # nothing of the outline lies outside the bitmap
        xs = [p[0] * scale for e in pen.edges for p in e]
        ys = [p[1] * scale for e in pen.edges for p in e]
        assert left <= min(xs) + 1e-3 and max(xs) <= left + w + 1e-3, ch
        assert max(ys) <= top + 1e-3 and top - h <= min(ys) + 1e-3, ch


def test_every_glyph_renders(font, ref):
    lib, f, _ = font
    for gid in range(len(ref.getGlyphOrder())):
        bmp = lib.of_font_render(f, gid, 13)
        assert bmp, gid
        lib.of_heap_free(bmp)


def test_damaged_fonts_are_rejected(font):
    lib, _, buf = font
    data = buf.raw
    assert not lib.of_font_open(ctypes.create_string_buffer(b"junk" * 10, 40), 40)
    for cut in (12, 200, 1000, 5000):
        piece = ctypes.create_string_buffer(data[:cut], cut)
        assert not lib.of_font_open(piece, cut)
