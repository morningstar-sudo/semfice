import ctypes
import random

import pytest


@pytest.fixture
def pt(lib):
    p, n, u = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint32

    def sig(name, res, *args):
        f = getattr(lib, name)
        f.restype, f.argtypes = res, list(args)

    sig("of_pt_new", p, p, n)
    sig("of_pt_free", None, p)
    sig("of_pt_length", n, p)
    sig("of_pt_newlines", n, p)
    sig("of_pt_piece_count", n, p)
    sig("of_pt_insert", ctypes.c_int, p, n, ctypes.c_char_p, n, u)
    sig("of_pt_delete", ctypes.c_int, p, n, n)
    sig("of_pt_set_style", ctypes.c_int, p, n, n, u)
    sig("of_pt_read", n, p, n, p, n)
    sig("of_pt_style_at", ctypes.c_int32, p, n)
    return lib


def read(lib, t, pos=0, count=None):
    if count is None:
        count = lib.of_pt_length(t)
    out = ctypes.create_string_buffer(count + 1)
    got = lib.of_pt_read(t, pos, out, count)
    return out.raw[:got]


def check(lib, t, text, styles):
    assert lib.of_pt_length(t) == len(text)
    assert read(lib, t) == bytes(text)
    assert lib.of_pt_newlines(t) == text.count(b"\n")
    for i in range(0, len(text), max(1, len(text) // 40)):
        assert lib.of_pt_style_at(t, i) == styles[i]
    assert lib.of_pt_style_at(t, len(text)) == -1


@pytest.mark.parametrize("seed", range(8))
def test_random_edits_match_a_model(pt, seed):
    rng = random.Random(seed)
    original = "".join(rng.choice("ab ệ\n") for _ in range(rng.randrange(0, 200))).encode()
    orig_buf = ctypes.create_string_buffer(original, len(original) + 1)
    t = pt.of_pt_new(orig_buf, len(original))
    text, styles = bytearray(original), [0] * len(original)
    for _ in range(600):
        r = rng.random()
        pos = rng.randrange(0, len(text) + 1)
        count = rng.randrange(0, min(40, len(text) - pos) + 1)
        if r < 0.5:
            piece = "".join(rng.choice("xy\nđ") for _ in range(rng.randrange(0, 30))).encode()
            style = rng.randrange(3)
            assert pt.of_pt_insert(t, pos, piece, len(piece), style) == 1
            text[pos:pos] = piece
            styles[pos:pos] = [style] * len(piece)
        elif r < 0.75:
            assert pt.of_pt_delete(t, pos, count) == 1
            del text[pos:pos + count]
            del styles[pos:pos + count]
        else:
            style = rng.randrange(3)
            assert pt.of_pt_set_style(t, pos, count, style) == 1
            styles[pos:pos + count] = [style] * count
        check(pt, t, text, styles)
        a = rng.randrange(0, len(text) + 1)
        assert read(pt, t, a, 25) == bytes(text[a:a + 25])
    # the borrowed original is never modified
    assert orig_buf.raw[:len(original)] == original
    pt.of_pt_free(t)


def test_typing_coalesces_into_one_piece(pt):
    t = pt.of_pt_new(None, 0)
    for i, ch in enumerate(b"xin chao ban"):
        assert pt.of_pt_insert(t, i, bytes([ch]), 1, 0)
    assert pt.of_pt_piece_count(t) == 1
    assert read(pt, t) == b"xin chao ban"
    assert pt.of_pt_set_style(t, 4, 4, 1)
    assert pt.of_pt_piece_count(t) == 3
    assert pt.of_pt_set_style(t, 4, 4, 0)
    assert pt.of_pt_piece_count(t) == 1
    pt.of_pt_free(t)


def test_out_of_range_is_rejected(pt):
    t = pt.of_pt_new(None, 0)
    assert pt.of_pt_insert(t, 1, b"a", 1, 0) == 0
    assert pt.of_pt_insert(t, 0, b"abc", 3, 0) == 1
    assert pt.of_pt_delete(t, 2, 2) == 0
    assert pt.of_pt_delete(t, 4, 0) == 0
    assert pt.of_pt_set_style(t, 0, 4, 1) == 0
    assert pt.of_pt_delete(t, 0, 2**63) == 0
    assert read(pt, t) == b"abc"
    pt.of_pt_free(t)
