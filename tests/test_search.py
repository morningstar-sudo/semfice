import ctypes
import random

import pytest

RANGES = [(0, 0x17F), (0x1A0, 0x1A1), (0x1AF, 0x1B0), (0x1E00, 0x1E95), (0x1EA0, 0x1EFF)]


@pytest.fixture
def search(lib):
    n = ctypes.c_size_t
    lib.of_text_find.restype = ctypes.c_int64
    lib.of_text_find.argtypes = [ctypes.c_char_p, n, ctypes.c_char_p, n, n]
    lib.of_fold.argtypes = [ctypes.c_uint32]
    return lib


def fold(c):
    cp = ord(c)
    lower = c.lower()
    if any(a <= cp <= b for a, b in RANGES) and len(lower) == 1 and cp != 0x130:
        return lower
    return c


def test_folding_matches_python(search):
    for a, b in RANGES:
        for cp in range(a, b + 1):
            if cp == 0x130:         # dotted capital I has no 1:1 lower case
                continue
            assert chr(search.of_fold(cp)) == fold(chr(cp)), hex(cp)
    assert search.of_fold(0x4E00) == 0x4E00


def test_find_matches_a_model(search):
    rng = random.Random(5)
    alphabet = "aAbBệỆđĐ ơƠ\n✓"
    for _ in range(3000):
        text = "".join(rng.choice(alphabet) for _ in range(rng.randrange(0, 30)))
        needle = "".join(rng.choice(alphabet) for _ in range(rng.randrange(0, 4)))
        start_char = rng.randrange(0, len(text) + 1)
        raw, pat = text.encode(), needle.encode()
        start = len(text[:start_char].encode())
        folded, wanted = "".join(map(fold, text)), "".join(map(fold, needle))
        at = folded.find(wanted, start_char) if needle else -1
        expected = len(text[:at].encode()) if at >= 0 else -1
        assert search.of_text_find(raw, len(raw), pat, len(pat), start) == expected, (text, needle, start)
