"""PNG and JPEG decoding (stb_image behind our own limits)."""
import ctypes
import io
import os
import random
import struct
import zlib

import pytest

SIDE, PIXELS = 8192, 16 * 1024 * 1024
ROUNDS = int(os.environ.get("SEMFICE_FUZZ_ROUNDS", "1500"))     # per sample file


@pytest.fixture(scope="module")
def decode(lib):
    p, i = ctypes.c_void_p, ctypes.c_int32
    lib.of_picture_decode.restype = p
    lib.of_picture_decode.argtypes = [p, ctypes.c_size_t, ctypes.POINTER(i), ctypes.POINTER(i)]

    def run(data):
        """(width, height, [0xRRGGBB, ...]) or None."""
        buf = ctypes.create_string_buffer(bytes(data), len(data))
        w, h = i(), i()
        pixels = lib.of_picture_decode(buf, len(data), ctypes.byref(w), ctypes.byref(h))
        if not pixels:
            return None
        out = list(struct.unpack(f"<{w.value * h.value}I", ctypes.string_at(pixels, w.value * h.value * 4)))
        lib.of_heap_free(pixels)
        return w.value, h.value, out
    return run


# ----------------------------------------------------------- a PNG encoder
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else b if pb <= pc else c


def filtered(raw_rows, bpp, kinds):
    out = bytearray()
    prev = bytes(len(raw_rows[0]))
    for row, kind in zip(raw_rows, kinds):
        out.append(kind)
        for x, v in enumerate(row):
            a = row[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            pred = (0, a, b, (a + b) // 2, paeth(a, b, c))[kind]
            out.append((v - pred) & 255)
        prev = row
    return bytes(out)


def png(width, height, ctype, depth, rows, palette=None, trns=None, kinds=None, split=1, level=6):
    """rows: lists of raw sample values per row (already channel-interleaved)."""
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    packed = []
    for row in rows:
        if depth == 16:
            packed.append(b"".join(struct.pack(">H", v) for v in row))
        elif depth == 8:
            packed.append(bytes(row))
        else:
            bits = "".join(format(v, f"0{depth}b") for v in row)
            bits += "0" * (-len(bits) % 8)
            packed.append(bytes(int(bits[i:i + 8], 2) for i in range(0, len(bits), 8)))
    bpp = max(1, channels * depth // 8)
    kinds = kinds or [r % 5 for r in range(height)]
    body = zlib.compress(filtered(packed, bpp, kinds), level)
    size = max(1, len(body) // split)
    idat = b"".join(chunk(b"IDAT", body[i:i + size]) for i in range(0, len(body), size))
    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, depth, ctype, 0, 0, 0))
    if palette:
        out += chunk(b"PLTE", bytes(c for rgb in palette for c in rgb))
    if trns is not None:
        out += chunk(b"tRNS", trns)
    return out + idat + chunk(b"IEND", b"")


def over_white(c, a):
    return (c * a + 255 * (255 - a) + 127) // 255


def pack(r, g, b, a=255):
    if a != 255:
        r, g, b = over_white(r, a), over_white(g, a), over_white(b, a)
    return r << 16 | g << 8 | b


def scale(v, depth):
    return {1: 255, 2: 85, 4: 17}.get(depth, 1) * v if depth < 8 else v >> (depth - 8)


def expected(width, height, ctype, depth, rows, palette=None, trns=None):
    out = []
    for row in rows:
        for x in range(width):
            if ctype == 0:
                g = scale(row[x], depth)
                out.append(pack(g, g, g))
            elif ctype == 2:
                r, g, b = (row[x * 3 + k] >> (depth - 8) for k in range(3))
                out.append(pack(r, g, b))
            elif ctype == 3:
                r, g, b = palette[row[x]]
                a = trns[row[x]] if trns and row[x] < len(trns) else 255
                out.append(pack(r, g, b, a))
            elif ctype == 4:
                g = row[x * 2] >> (depth - 8)
                out.append(pack(g, g, g, row[x * 2 + 1] >> (depth - 8)))
            else:
                r, g, b, a = (row[x * 4 + k] >> (depth - 8) for k in range(4))
                out.append(pack(r, g, b, a))
    return out


CASES = [(0, 1), (0, 2), (0, 4), (0, 8), (0, 16), (2, 8), (2, 16), (3, 1), (3, 2), (3, 4), (3, 8),
         (4, 8), (4, 16), (6, 8), (6, 16)]


def sample_rows(width, height, ctype, depth, rng):
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    top = (1 << depth) - 1 if ctype != 3 else min((1 << depth) - 1, 15)
    return [[rng.randrange(top + 1) for _ in range(width * channels)] for _ in range(height)]


@pytest.mark.parametrize("ctype,depth", CASES)
@pytest.mark.parametrize("width,height", [(1, 1), (7, 5), (33, 9)])
def test_every_colour_type_and_depth(decode, ctype, depth, width, height):
    rng = random.Random(ctype * 100 + depth + width)
    rows = sample_rows(width, height, ctype, depth, rng)
    palette = [(rng.randrange(256), rng.randrange(256), rng.randrange(256)) for _ in range(16)] if ctype == 3 else None
    trns = bytes(rng.randrange(256) for _ in range(5)) if ctype == 3 else None
    data = png(width, height, ctype, depth, rows, palette, trns, split=3)
    assert decode(data) == (width, height, expected(width, height, ctype, depth, rows, palette, trns))


@pytest.mark.parametrize("kind", range(5))
def test_each_row_filter(decode, kind):
    rng = random.Random(kind)
    rows = sample_rows(40, 12, 6, 8, rng)
    data = png(40, 12, 6, 8, rows, kinds=[kind] * 12)
    assert decode(data)[2] == expected(40, 12, 6, 8, rows)


@pytest.mark.parametrize("level", [0, 1, 9])
def test_stored_fixed_and_dynamic_blocks(decode, level):
    rows = [[(x * y) & 255 for x in range(3 * 200)] for y in range(60)]      # compresses well
    data = png(200, 60, 2, 8, rows, level=level)
    assert decode(data)[2] == expected(200, 60, 2, 8, rows)


def test_vietnamese_flag_is_not_flattened(decode):
    """A red field with a yellow star of rough shape: colours come out as put in."""
    rows = []
    for y in range(32):
        row = []
        for x in range(48):
            inside = abs(x - 24) + abs(y - 16) < 9
            row += [255, 255, 0] if inside else [218, 37, 29]
        rows.append(row)
    w, h, pixels = decode(png(48, 32, 2, 8, rows))
    assert pixels[16 * 48 + 24] == 0xFFFF00 and pixels[0] == 0xDA251D


# ------------------------------------------------------------------ refusals
def test_limits_are_checked_before_decoding(decode):
    huge = png(1, 1, 0, 8, [[0]])
    for width, height in [(SIDE + 1, 1), (1, SIDE + 1), (SIDE, SIDE), (0, 5), (5, 0)]:
        header = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
        forged = huge[:8] + chunk(b"IHDR", header) + huge[33:]
        assert decode(forged) is None, (width, height)
    assert decode(png(SIDE, 1, 0, 8, [[7] * SIDE]))[:2] == (SIDE, 1)


def test_interlaced_files_are_refused_not_misread(decode):
    data = bytearray(png(8, 8, 0, 8, [[1] * 8] * 8))
    data[28] = 1
    data[29:33] = struct.pack(">I", zlib.crc32(bytes(data[12:29])))
    assert decode(bytes(data)) is None


def test_not_pictures(decode):
    for junk in (b"", b"\x89PNG", b"\x89PNG\r\n\x1a\n" + bytes(40), b"GIF89a" + bytes(40), b"\xff\xd8\xff", bytes(100)):
        assert decode(junk) is None


def test_a_zip_bomb_png_is_bounded(decode):
    """8192 x 2048 zeros compresses to a few kilobytes: it must still decode or
    fail cleanly, with memory taken only for its own size."""
    data = png(SIDE, 2048, 0, 8, [[0] * SIDE] * 2048, kinds=[0] * 2048, level=9)
    assert len(data) < 100_000
    result = decode(data)
    assert result is None or result[:2] == (SIDE, 2048)


# ------------------------------------------------------------------- damage
def test_damaged_files_never_crash(decode):
    rng = random.Random(5)
    samples = []
    for ctype, depth in [(2, 8), (3, 4), (6, 16), (0, 1)]:
        rows = sample_rows(30, 20, ctype, depth, rng)
        palette = [(i * 16, 255 - i * 16, i) for i in range(16)] if ctype == 3 else None
        samples.append(png(30, 20, ctype, depth, rows, palette, split=4))
    for data in samples:
        for cut in range(0, len(data), 7):
            decode(data[:cut])
        for _ in range(ROUNDS):
            bad = bytearray(data)
            for _ in range(rng.choice((1, 2, 5, 30))):
                bad[rng.randrange(len(bad))] = rng.choice((0, 255, rng.randrange(256)))
            decode(bytes(bad))


# --------------------------------------------------------------------- JPEG
PIL = pytest.importorskip("PIL.Image")


def triples(image, n=3):
    raw = image.tobytes()
    return [tuple(raw[i:i + n]) for i in range(0, len(raw), n)]


def jpeg(image, **options):
    out = io.BytesIO()
    image.save(out, "JPEG", **options)
    return out.getvalue()


def smooth(width, height, mode="RGB"):
    image = PIL.new(mode, (width, height))
    px = image.load()
    for y in range(height):
        for x in range(width):
            r, g, b = (x * 255 // max(1, width - 1), y * 255 // max(1, height - 1), (x + y) * 255 // max(2, width + height - 2))
            px[x, y] = (r, g, b) if mode == "RGB" else (r + g) // 2
    return image


def close(a, b, tolerance=6):
    return all(abs((p >> s & 255) - (q >> s & 255)) <= tolerance for p, q in zip(a, b) for s in (0, 8, 16))


@pytest.mark.parametrize("options", [
    dict(quality=90), dict(quality=50), dict(quality=95, subsampling=0), dict(quality=80, subsampling=1),
    dict(quality=85, progressive=True), dict(quality=85, optimize=True), dict(quality=90, restart_marker_blocks=3)])
@pytest.mark.parametrize("size", [(16, 16), (50, 33), (1, 1), (129, 7)])
def test_jpeg_agrees_with_libjpeg(decode, options, size):
    image = smooth(*size)
    data = jpeg(image, **options)
    reference = PIL.open(io.BytesIO(data)).convert("RGB")
    got = decode(data)
    assert got and got[:2] == size
    want = [r << 16 | g << 8 | b for r, g, b in triples(reference)]
    # 4:2:2 is upsampled differently by the two libraries; the usual cases agree to 2
    assert close(got[2], want, 12 if options.get("subsampling") == 1 else 3)


def test_greyscale_jpeg(decode):
    data = jpeg(smooth(40, 24, "L"), quality=90)
    reference = PIL.open(io.BytesIO(data)).convert("RGB")
    got = decode(data)
    assert got[:2] == (40, 24) and close(got[2], [r << 16 | g << 8 | b for r, g, b in triples(reference)])


def test_damaged_jpegs_never_crash(decode):
    rng = random.Random(9)
    base = [jpeg(smooth(40, 30), quality=80), jpeg(smooth(40, 30), quality=80, progressive=True),
            jpeg(smooth(33, 17), quality=60, subsampling=0, restart_marker_blocks=2)]
    for data in base:
        for cut in range(0, len(data), 5):
            decode(data[:cut])
        for _ in range(ROUNDS):
            bad = bytearray(data)
            for _ in range(rng.choice((1, 2, 5, 30))):
                bad[rng.randrange(len(bad))] = rng.choice((0, 255, rng.randrange(256)))
            decode(bytes(bad))


def test_png_made_by_pillow_decodes_like_pillow(decode):
    for mode in ("RGB", "RGBA", "L", "LA", "P", "1"):
        image = smooth(37, 21).convert(mode)
        out = io.BytesIO()
        image.save(out, "PNG")
        reference = PIL.open(io.BytesIO(out.getvalue())).convert("RGBA")
        want = [pack(r, g, b, a) for r, g, b, a in triples(reference, 4)]
        got = decode(out.getvalue())
        assert got == (37, 21, want), mode


@pytest.mark.parametrize("shade", [0, 100, 255])
def test_progressive_jpeg_with_many_blocks(decode, shade):
    """stb_image 2.32 to 2.34 had a fault here that this guards against: an
    all-grey picture of several blocks came out 28 levels wrong."""
    for size in [(32, 32), (64, 40)]:
        image = PIL.new("L", size, shade)
        for progressive in (False, True):
            data = jpeg(image, quality=90, progressive=progressive)
            got = decode(data)
            assert got and set(got[2]) <= {pack(shade, shade, shade), pack(shade + 1, shade + 1, shade + 1),
                                           pack(shade - 1, shade - 1, shade - 1)}, (size, progressive)
    ramp = PIL.new("L", (64, 32))
    ramp.putdata([x * 4 for y in range(32) for x in range(64)])
    data = jpeg(ramp, quality=95, progressive=True)
    reference = triples(PIL.open(io.BytesIO(data)).convert("RGB"))
    assert close(decode(data)[2], [r << 16 | g << 8 | b for r, g, b in reference], 3)
