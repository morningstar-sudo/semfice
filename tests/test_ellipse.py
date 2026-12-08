import ctypes
import math

import pytest

from test_gfx import Surface, gfx  # noqa: F401


def draw(lib, w, h, rect, colour=0xFFFFFFFF, clip=None):
    p, i, u = ctypes.c_void_p, ctypes.c_int32, ctypes.c_uint32
    lib.of_cmd_ellipse.argtypes = [p, i, i, i, i, u]
    pixels = (ctypes.c_uint32 * (w * h))()
    surf = Surface(ctypes.addressof(pixels), w, h, w)
    cmds = lib.of_cmd_new()
    if clip:
        lib.of_cmd_clip_push(cmds, *clip)
    lib.of_cmd_ellipse(cmds, *rect, colour)
    lib.of_gfx_execute(cmds, ctypes.byref(surf), None)
    lib.of_cmd_free(cmds)
    return [v & 255 for v in pixels]


@pytest.mark.parametrize("rect", [(2, 3, 60, 40), (1, 1, 7, 7), (5, 5, 90, 12), (0, 0, 3, 50)])
def test_area_and_symmetry(gfx, rect):  # noqa: F811
    x, y, w, h = rect
    grey = draw(gfx, 100, 60, rect)
    area = sum(grey) / 255
    assert abs(area - math.pi * w * h / 4) <= max(2.0, 0.03 * area)
    rows = [grey[r * 100:(r + 1) * 100] for r in range(60)]
    for r in range(h):
        line = rows[y + r][x:x + w]
        assert all(abs(a - b) <= 1 for a, b in zip(line, line[::-1])), r
        assert line == rows[y + h - 1 - r][x:x + w]
    outside = [grey[r * 100 + c] for r in range(60) for c in range(100)
               if not (x <= c < x + w and y <= r < y + h)]
    assert not any(outside)


def test_clip_and_offscreen(gfx):  # noqa: F811
    full = draw(gfx, 40, 30, (-10, -5, 60, 40))
    assert full[15 * 40 + 20] == 255
    part = draw(gfx, 40, 30, (-10, -5, 60, 40), clip=(5, 6, 10, 8))
    for r in range(30):
        for c in range(40):
            inside = 5 <= c < 15 and 6 <= r < 14
            assert part[r * 40 + c] == (full[r * 40 + c] if inside else 0)
    for rect in [(100, 100, 10, 10), (0, 0, 0, 10), (0, 0, 10, -3), (0, 0, 2**31 - 1, 5)]:
        draw(gfx, 40, 30, rect)
