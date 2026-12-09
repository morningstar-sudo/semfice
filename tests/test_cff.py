"""OpenType fonts with CFF outlines, compared with fontTools."""
import ctypes
import io
import os
import random
import struct

import pytest

pytest.importorskip("fontTools")
from fontTools.fontBuilder import FontBuilder  # noqa: E402
from fontTools.misc.psCharStrings import T2CharString  # noqa: E402
from fontTools.pens.t2CharStringPen import T2CharStringPen  # noqa: E402
from fontTools.ttLib import TTFont  # noqa: E402

from conftest import ROOT  # noqa: E402
from test_font import SAMPLE, Flatten, reference_coverage  # noqa: E402

FONTS = os.path.join(ROOT, "assets", "fonts")


class Cubic(Flatten):
    def _curveToOne(self, b, c, d):
        a = self.cur
        for i in range(1, 33):
            t = i / 32
            u = 1 - t
            self._lineTo(tuple(u ** 3 * a[k] + 3 * u * u * t * b[k] + 3 * u * t * t * c[k] + t ** 3 * d[k]
                               for k in (0, 1)))


def build_otf(order, cmap, charstrings, metrics, family="Thử CFF", local=(), glob=(), bounds=True):
    fb = FontBuilder(1000, isTTF=False)
    fb.font.recalcBBoxes = bounds
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupCFF("ThuCFF-Regular", {}, charstrings, {})
    cff = fb.font["CFF "].cff
    if local:
        from fontTools.cffLib import SubrsIndex
        private = cff.topDictIndex[0].Private
        private.Subrs = SubrsIndex()
        for program in local:
            private.Subrs.append(T2CharString(program=list(program), private=private,
                                              globalSubrs=cff.GlobalSubrs))
    for program in glob:
        cff.GlobalSubrs.append(T2CharString(program=list(program), globalSubrs=cff.GlobalSubrs))
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=900, descent=-250)
    fb.setupNameTable({"familyName": family, "styleName": "Regular", "psName": "ThuCFF-Regular"})
    fb.setupOS2(fsType=0, fsSelection=64)
    fb.setupPost()
    out = io.BytesIO()
    fb.save(out)
    return out.getvalue()


def noto_as_cff(family="Thử CFF", extra=""):
    """The characters of SAMPLE and ASCII, with cubic outlines."""
    source = TTFont(os.path.join(FONTS, "NotoSans-Regular.ttf"))
    glyphs, best = source.getGlyphSet(), source.getBestCmap()
    cmap = {ord(c): best[ord(c)] for c in SAMPLE + extra + "".join(map(chr, range(32, 127)))}
    order = [".notdef"] + sorted(set(cmap.values()) - {".notdef"})
    charstrings, metrics = {}, {}
    scale = 1000 / source["head"].unitsPerEm
    from fontTools.pens.transformPen import TransformPen
    for glyph in order:
        width = round(glyphs[glyph].width * scale)
        pen = T2CharStringPen(width, glyphs)
        glyphs[glyph].draw(TransformPen(pen, (scale, 0, 0, scale, 0, 0)))
        charstrings[glyph] = pen.getCharString()
        metrics[glyph] = (width, 0)
    return build_otf(order, cmap, charstrings, metrics, family)


# every path operator, with and without the optional values
OPERATORS = {
    "rline": [500, 100, 100, "rmoveto", 300, 0, 0, 400, -300, 0, "rlineto", "endchar"],
    "hline": [100, 100, "rmoveto", 300, 200, -100, 150, -200, "hlineto", "endchar"],
    "vline": [100, "hmoveto", 100, "vmoveto", 300, 200, 150, -100, "vlineto", "endchar"],
    "rrcurve": [100, 100, "rmoveto", 0, 200, 100, 200, 200, 0, 200, 0, 100, -200, 0, -200,
                "rrcurveto", "endchar"],
    "curveline": [100, 100, "rmoveto", 0, 200, 100, 200, 200, 0, 50, 0, 100, -100, 50, -200,
                  -100, -100, "rcurveline", "endchar"],
    "linecurve": [100, 100, "rmoveto", 0, 300, 200, 100, 200, 0, 0, -150, 0, -150, -100, -100,
                  "rlinecurve", "endchar"],
    "vvcurve": [100, 100, "rmoveto", 40, 150, 100, 150, 100, 200, 100, 0, 150, "vvcurveto",
                300, -100, "rlineto", "endchar"],
    "hhcurve": [100, 400, "rmoveto", 40, 150, 100, 150, 100, 200, 100, -100, 150, "hhcurveto",
                -100, -400, "rlineto", "endchar"],
    "hvcurve4": [100, 100, "rmoveto", 200, 100, 100, 200, 150, -100, 100, -200, "hvcurveto", "endchar"],
    "hvcurve5": [100, 100, "rmoveto", 200, 100, 100, 200, 60, "hvcurveto", "endchar"],
    "vhcurve9": [100, 100, "rmoveto", 200, 100, 100, 200, 150, 100, -100, -200, 40, "vhcurveto",
                 "endchar"],
    "flex": [100, 100, "rmoveto", 100, 100, 100, 50, 100, 0, 100, 0, 100, -50, 100, -100, 50,
             "flex", -300, 400, "rlineto", "endchar"],
    "hflex": [100, 100, "rmoveto", 100, 100, 80, 100, 100, 100, 100, "hflex", -300, 400,
              "rlineto", "endchar"],
    "hflex1": [100, 100, "rmoveto", 100, 40, 100, 60, 100, 100, 100, -30, 100, "hflex1",
               -300, 400, "rlineto", "endchar"],
    "flex1h": [100, 100, "rmoveto", 100, 60, 100, 40, 100, 0, 100, -20, 100, -30, 90, "flex1",
               -300, 400, "rlineto", "endchar"],
    "flex1v": [400, 100, "rmoveto", 60, 100, 40, 100, 0, 100, -20, 100, -30, 100, 90, "flex1",
               -300, -200, "rlineto", "endchar"],
    "fixed": [100.5, 100.25, "rmoveto", 300.75, 0.5, -0.25, 400.125, "rlineto", "endchar"],
    "large": [-107, 1000, "rmoveto", 1131, -900, -300, 500, "rlineto", "endchar"],
    "hints": [500, 10, 20, 100, 20, "hstemhm", 30, 40, "hintmask", b"\xe0", 100, 100, "rmoveto",
              400, 0, 0, 400, "rlineto", "cntrmask", b"\x80", -400, "hlineto", "endchar"],
    "subr": [100, 100, "rmoveto", -107, "callsubr", -107, "callgsubr", "endchar"],
}
LOCAL = [[300, 0, 0, 200, "rlineto", -106, "callsubr", "return"], [-100, 100, "rlineto", "return"]]
GLOBAL = [[-200, 0, "rlineto", "return"]]


def operators_font():
    order = [".notdef"] + list(OPERATORS)
    charstrings = {".notdef": T2CharString(program=["endchar"])}
    charstrings.update({n: T2CharString(program=list(p)) for n, p in OPERATORS.items()})
    cmap = {0x41 + i: name for i, name in enumerate(OPERATORS)}
    return build_otf(order, cmap, charstrings, {n: (600, 0) for n in order}, local=LOCAL, glob=GLOBAL)


@pytest.fixture(scope="module")
def api(lib):
    p, i = ctypes.c_void_p, ctypes.c_int32
    lib.of_font_open.restype, lib.of_font_open.argtypes = p, [p, ctypes.c_size_t]
    lib.of_font_glyph_index.argtypes = [p, i]
    lib.of_font_advance.argtypes = [p, i]
    lib.of_font_render.restype, lib.of_font_render.argtypes = p, [p, i, i]
    return lib


def open_font(lib, data):
    buf = ctypes.create_string_buffer(data, len(data))
    return lib.of_font_open(buf, len(data)), buf


def render(lib, font, gid, size):
    bmp = lib.of_font_render(font, gid, size)
    if not bmp:
        return None
    w, h, left, top = struct.unpack("<iiii", ctypes.string_at(bmp, 16))
    pixels = ctypes.string_at(bmp + 16, w * h)
    lib.of_heap_free(bmp)
    return w, h, left, top, pixels


def compare(lib, data, names, size):
    font, _buf = open_font(lib, data)
    assert font
    ref = TTFont(io.BytesIO(data))
    glyphs = ref.getGlyphSet()
    scale = size / ref["head"].unitsPerEm
    for name in names:
        gid = ref.getGlyphID(name)
        assert lib.of_font_advance(font, gid) == ref["hmtx"].metrics[name][0], name
        got = render(lib, font, gid, size)
        assert got, name
        w, h, left, top, pixels = got
        pen = Cubic(glyphs)
        glyphs[name].draw(pen)
        if not pen.edges:
            assert (w, h) == (0, 0), name
            continue
        xs = [p[0] * scale for e in pen.edges for p in e]
        ys = [p[1] * scale for e in pen.edges for p in e]
        # nothing of the outline lies outside the bitmap
        assert left <= min(xs) + 0.02 and max(xs) <= left + w + 0.02, (name, left, w, min(xs), max(xs))
        assert max(ys) <= top + 0.02 and top - h <= min(ys) + 0.02, (name, top, h)
        want = reference_coverage(pen.edges, scale, left, top, w, h, sub=32 if size < 20 else 8)
        diff = sum(abs(a - b) for a, b in zip(pixels, want)) / len(want)
        assert diff < 6, (name, size, diff)
        assert abs(sum(pixels) - sum(want)) <= 0.06 * sum(want) + 255, (name, size)


@pytest.mark.parametrize("size", [11, 40])
def test_every_operator_draws_like_fonttools(api, size):
    compare(api, operators_font(), list(OPERATORS), size)


@pytest.mark.parametrize("size", [11, 16, 40])
def test_a_converted_font(api, size):
    data = noto_as_cff()
    ref = TTFont(io.BytesIO(data))
    best = ref.getBestCmap()
    font, _buf = open_font(api, data)
    for ch in SAMPLE:
        assert api.of_font_glyph_index(font, ord(ch)) == ref.getGlyphID(best[ord(ch)])
    compare(api, data, sorted({best[ord(c)] for c in SAMPLE}), size)


def cff_range(data):
    count = struct.unpack(">H", data[4:6])[0]
    for i in range(count):
        tag, _, offset, length = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        if tag == b"CFF ":
            return offset, length
    raise AssertionError("no CFF table")


@pytest.mark.parametrize("make", [operators_font, noto_as_cff])
def test_damaged_tables_do_no_harm(api, make):
    data = make()
    offset, length = cff_range(data)
    rng = random.Random(int(os.environ.get("SEMFICE_FUZZ_SEED", "7")))
    count = struct.unpack(">H", data[4:6])[0]
    assert count
    for _ in range(int(os.environ.get("SEMFICE_FUZZ_ROUNDS", "300"))):
        bad = bytearray(data)
        for _ in range(rng.choice((1, 2, 8, 40))):
            bad[offset + rng.randrange(length)] = rng.choice((0, 255, 10, 29, rng.randrange(256)))
        font, _buf = open_font(api, bytes(bad))
        if not font:
            continue
        for gid in rng.sample(range(20), 8):
            render(api, font, gid, rng.choice((9, 32)))
        api.of_heap_free(font)


def test_endless_subroutines_stop(api):
    """A subroutine that calls itself many times over ends quickly."""
    loop = [-107, "callsubr"] * 20 + ["return"]
    data = build_otf([".notdef", "a"], {65: "a"},
                     {".notdef": T2CharString(program=["endchar"]),
                      "a": T2CharString(program=[-107, "callsubr", "endchar"])},
                     {".notdef": (500, 0), "a": (500, 0)}, local=[loop], bounds=False)
    font, _buf = open_font(api, data)
    assert font
    assert render(api, font, 1, 20)[:2] == (0, 0)


def test_cut_files_are_rejected(api):
    data = noto_as_cff()
    offset, length = cff_range(data)
    for cut in (offset + 3, offset + 20, offset + length - 1):
        assert not open_font(api, data[:cut])[0]
