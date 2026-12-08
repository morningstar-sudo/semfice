import ctypes
import random
import struct

import pytest


class Surface(ctypes.Structure):
    _fields_ = [("pixels", ctypes.c_void_p), ("w", ctypes.c_int32),
                ("h", ctypes.c_int32), ("stride", ctypes.c_int32)]


@pytest.fixture
def gfx(lib):
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    lib.of_cmd_new.restype = p
    lib.of_cmd_free.argtypes = [p]
    lib.of_cmd_reset.argtypes = [p]
    lib.of_cmd_rect.argtypes = [p, i, i, i, i, u]
    lib.of_cmd_clip_push.argtypes = [p, i, i, i, i]
    lib.of_cmd_clip_pop.argtypes = [p]
    lib.of_gfx_execute.argtypes = [p, p, p]
    lib.of_gfx_bmp_encode.restype = ctypes.c_size_t
    lib.of_gfx_bmp_encode.argtypes = [p, p]
    return lib


def blend(dst, src):
    a = src >> 24
    if a == 0:
        return dst
    if a == 255:
        return src & 0xFFFFFF
    out = 0
    for shift in (0, 8, 16):
        s, d = (src >> shift) & 255, (dst >> shift) & 255
        out |= ((s * a + d * (255 - a) + 127) // 255) << shift
    return out


def inter(a, b):
    x0, y0 = max(a[0], b[0]), max(a[1], b[1])
    return (x0, y0, max(x0, min(a[2], b[2])), max(y0, min(a[3], b[3])))


def box(x, y, w, h):
    return (x, y, x + w, y + h)


def render(lib, w, h, stride, ops, damage=None):
    buf = (ctypes.c_uint32 * (stride * h))(*([0x123456] * (stride * h)))
    surf = Surface(ctypes.addressof(buf), w, h, stride)
    cmds = lib.of_cmd_new()
    for op in ops:
        if op[0] == "rect":
            lib.of_cmd_rect(cmds, *op[1:])
        elif op[0] == "push":
            lib.of_cmd_clip_push(cmds, *op[1:])
        else:
            lib.of_cmd_clip_pop(cmds)
    dmg = (ctypes.c_int32 * 4)(*damage) if damage else None
    lib.of_gfx_execute(cmds, ctypes.byref(surf), dmg)
    lib.of_cmd_free(cmds)
    return buf, surf


def model(w, h, stride, ops, damage=None):
    buf = [0x123456] * (stride * h)
    base = (0, 0, w, h)
    if damage:
        base = inter(base, box(*damage))
    clips = [base]
    for op in ops:
        if op[0] == "push":
            clips.append(inter(clips[-1], box(*op[1:])))
        elif op[0] == "pop":
            if len(clips) > 1:
                clips.pop()
        else:
            x0, y0, x1, y1 = inter(clips[-1], box(*op[1:5]))
            for y in range(y0, y1):
                for x in range(x0, x1):
                    buf[y * stride + x] = blend(buf[y * stride + x], op[5])
    return buf


def random_ops(rng):
    def coord():
        return rng.choice([rng.randrange(-30, 60), rng.randrange(-5, 5), 2**31 - 5, -2**31])

    def size():
        return rng.choice([rng.randrange(-5, 50), rng.randrange(0, 80), 2**31 - 1])

    ops, depth = [], 0
    for _ in range(rng.randrange(1, 25)):
        r = rng.random()
        if r < 0.15 and depth < 12:
            ops.append(("push", coord(), coord(), size(), size()))
            depth += 1
        elif r < 0.25:
            ops.append(("pop",))
            depth = max(0, depth - 1)
        else:
            alpha = rng.choice([0, 1, 128, 254, 255, 255])
            ops.append(("rect", coord(), coord(), size(), size(),
                        (alpha << 24) | rng.randrange(1 << 24)))
    return ops


def test_command_buffer_matches_reference(gfx):
    rng = random.Random(3)
    for _ in range(300):
        w, h = rng.randrange(1, 48), rng.randrange(1, 40)
        stride = w + rng.randrange(0, 4)
        ops = random_ops(rng)
        damage = None
        if rng.random() < 0.4:
            damage = (rng.randrange(-10, w), rng.randrange(-10, h),
                      rng.randrange(0, 40), rng.randrange(0, 40))
        got, _ = render(gfx, w, h, stride, ops, damage)
        assert list(got) == model(w, h, stride, ops, damage), (w, h, ops, damage)


def test_many_commands_grow_the_buffer(gfx):
    ops = [("rect", i % 30, i % 20, 3, 3, 0xFF000000 | i) for i in range(5000)]
    got, _ = render(gfx, 32, 24, 32, ops)
    assert list(got) == model(32, 24, 32, ops)


def test_bmp_encoding(gfx):
    ops = [("rect", 0, 0, 7, 5, 0xFF102030), ("rect", 2, 1, 3, 2, 0x80FFFFFF)]
    pixels, surf = render(gfx, 7, 5, 9, ops)
    size = gfx.of_gfx_bmp_encode(ctypes.byref(surf), None)
    assert size == 54 + 7 * 5 * 4
    out = ctypes.create_string_buffer(size)
    assert gfx.of_gfx_bmp_encode(ctypes.byref(surf), out) == size
    magic, length, _, offset = struct.unpack_from("<2sIII", out.raw, 0)
    assert (magic, length, offset) == (b"BM", size, 54)
    assert struct.unpack_from("<IiiHH", out.raw, 14) == (40, 7, -5, 1, 32)
    body = struct.unpack_from("<35I", out.raw, 54)
    assert list(body) == [pixels[y * 9 + x] for y in range(5) for x in range(7)]


def test_lines_are_anti_aliased_and_clipped(gfx):
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    gfx.of_cmd_line.argtypes = [p, p, u, i]
    pixels = (ctypes.c_uint32 * (40 * 30))()
    surface = Surface(ctypes.addressof(pixels), 40, 30, 40)
    buf = gfx.of_cmd_new()
    gfx.of_cmd_clip_push(buf, 0, 0, 30, 30)
    gfx.of_cmd_line(buf, (ctypes.c_int32 * 4)(5, 10, 100, 10), 0xFFFF0000, 4)    # level
    gfx.of_cmd_line(buf, (ctypes.c_int32 * 4)(2, 15, 28, 28), 0xFF00FF00, 1)     # slanted
    gfx.of_cmd_line(buf, (ctypes.c_int32 * 4)(-50, -50, -50, -50), 0xFFFFFFFF, 3)
    gfx.of_cmd_clip_pop(buf)
    gfx.of_gfx_execute(buf, ctypes.byref(surface), None)
    column = [pixels[y * 40 + 15] >> 16 & 255 for y in range(5, 15)]
    assert column == [0, 0, 0, 255, 255, 255, 255, 0, 0, 0] and not any(pixels[y * 40 + 35] for y in range(30))
    greens = [v >> 8 & 255 for v in pixels[40 * 15:]]
    assert any(0 < g < 255 for g in greens) and sum(g > 0 for g in greens) >= 26
    gfx.of_cmd_free(buf)


def draw(gfx, width, height, paint):
    pixels = (ctypes.c_uint32 * (width * height))()
    surface = Surface(ctypes.addressof(pixels), width, height, width)
    buf = gfx.of_cmd_new()
    paint(buf)
    gfx.of_gfx_execute(buf, ctypes.byref(surface), None)
    gfx.of_cmd_free(buf)
    return lambda x, y: pixels[y * width + x] >> 16 & 255


def test_bezier_curves_pass_where_they_should(gfx):
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    gfx.of_cmd_bezier.argtypes = [p, p, i, u, i]
    quad = (ctypes.c_int32 * 6)(0, 90, 50, -10, 100, 90)          # apex (50, 40)
    red = draw(gfx, 101, 100, lambda b: gfx.of_cmd_bezier(b, quad, 3, 0xFFFF0000, 4))
    assert red(50, 40) == 255 and red(50, 30) == 0 and red(50, 60) == 0 and red(1, 88) > 200
    cubic = (ctypes.c_int32 * 8)(0, 10, 33, 90, 66, 90, 100, 10)  # bottom (50, 70)
    red = draw(gfx, 101, 100, lambda b: gfx.of_cmd_bezier(b, cubic, 4, 0xFFFF0000, 4))
    assert red(50, 70) == 255 and red(50, 80) == 0 and red(50, 20) == 0
    # translucent strokes are covered once, also where segments overlap
    half = draw(gfx, 101, 100, lambda b: gfx.of_cmd_bezier(b, quad, 3, 0x80FF0000, 12))
    assert max(half(x, y) for x in range(101) for y in range(100)) == 128
    draw(gfx, 20, 20, lambda b: gfx.of_cmd_bezier(b, quad, 2, 0xFFFF0000, 4))     # refused
    draw(gfx, 20, 20, lambda b: gfx.of_cmd_bezier(b, quad, 3, 0xFFFF0000, 4))     # clipped


def test_rounded_rectangles(gfx):
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    gfx.of_cmd_round_rect.argtypes = [p, p, u, i]
    box = (ctypes.c_int32 * 4)(10, 10, 60, 40)
    red = draw(gfx, 80, 60, lambda b: gfx.of_cmd_round_rect(b, box, 0xFFFF0000, 12))
    assert red(40, 30) == 255 and red(40, 10) == 255 and red(10, 30) == 255
    assert [red(x, y) for x, y in ((10, 10), (69, 10), (10, 49), (69, 49))] == [0] * 4
    assert any(0 < red(x, 11) < 255 for x in range(10, 25))
    assert red(9, 30) == 0 and red(70, 30) == 0
    square = draw(gfx, 80, 60, lambda b: gfx.of_cmd_round_rect(b, box, 0xFFFF0000, 0))
    assert square(10, 10) == 255 and square(69, 49) == 255
    pill = draw(gfx, 80, 60, lambda b: gfx.of_cmd_round_rect(b, box, 0xFFFF0000, 500))
    assert pill(40, 10) == 255 and pill(12, 12) == 0 and pill(10, 30) > 200
