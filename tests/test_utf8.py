import ctypes
import random


def count(lib, data):
    buf = ctypes.create_string_buffer(data, len(data) + 1)
    return lib.of_utf8_count(buf, len(data))


def expected(data):
    try:
        return len(data.decode("utf-8"))
    except UnicodeDecodeError:
        return -1


def test_every_codepoint_roundtrips(lib):
    out = ctypes.create_string_buffer(4)
    cp_out = ctypes.c_uint32()
    for cp in list(range(0, 0x3000)) + list(range(0x3000, 0x110000, 97)) + [0xD7FF, 0xE000, 0x10FFFF]:
        n = lib.of_utf8_encode(cp, out)
        if 0xD800 <= cp <= 0xDFFF:
            assert n == 0
            continue
        assert out.raw[:n] == chr(cp).encode()
        assert lib.of_utf8_decode(out, n, ctypes.byref(cp_out)) == n
        assert cp_out.value == cp
    assert lib.of_utf8_encode(0x110000, out) == 0
    assert lib.of_utf8_encode(0xD800, out) == 0


def test_invalid_sequences(lib):
    for bad in [b"\x80", b"\xc0\xaf", b"\xc1\xbf", b"\xe0\x80\x80", b"\xed\xa0\x80",
                b"\xf0\x80\x80\x80", b"\xf4\x90\x80\x80", b"\xf5\x80\x80\x80",
                b"\xc3", b"\xe1\xbb", b"ab\xff"]:
        assert count(lib, bad) == -1, bad


def test_count_vietnamese_and_long_ascii(lib):
    for s in ["", "Tiếng Việt có dấu: ắằẳẵặ ỨỪỬỮỰ", "a" * 1000, "a" * 31 + "ệ" + "b" * 40]:
        assert count(lib, s.encode()) == len(s)


def test_fuzz_matches_python(lib):
    rng = random.Random(7)
    alphabet = [0, 0x41, 0x7F, 0x80, 0xBF, 0xC0, 0xC2, 0xDF, 0xE0, 0xE1, 0xED,
                0xEF, 0xF0, 0xF4, 0xF5, 0xFF, 0x9F, 0xA0, 0x90, 0x8F]
    for _ in range(20000):
        data = bytes(rng.choice(alphabet) for _ in range(rng.randrange(0, 24)))
        assert count(lib, data) == expected(data), data
