import ctypes
import os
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


# ------------------------------------------------------------- ignoring accents
def test_accents_can_be_ignored(lib, search):
    import unicodedata
    from conftest import ROOT
    with open(os.path.join(ROOT, "assets", "unicode", "nfc.bin"), "rb") as fh:
        data = fh.read()
    keep = ctypes.create_string_buffer(data, len(data))
    lib.of_nfc_set_table.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    lib.of_nfc_set_table(keep, len(data))

    def find(text, needle, start=0):
        raw, pat = text.encode(), needle.encode()
        return search.of_text_find(raw, len(raw), pat, len(pat), start)

    text = "Đường về: TIẾNG Việt, ma má mà mả mã mạ"
    at = lambda word: len(text[:text.index(word)].encode())
    try:
        assert find(text, "tieng") == -1
        search.of_search_ignore_accents(1)
        for needle, word in [("tieng", "TIẾNG"), ("duong ve", "Đường"), ("DUONG", "Đường"), ("viet", "Việt"),
                             ("tiêng", "TIẾNG"), ("mạ", "ma")]:
            assert find(text, needle) == at(word), needle
        assert find(text, "ma", at("má")) == at("má")
        # marks that have no composite do not get in the way
        assert find(unicodedata.normalize("NFC", "q̂́uan"), "quan") == 0
        assert find(text, "xyz") == -1
    finally:
        search.of_search_ignore_accents(0)
        lib.of_nfc_set_table(None, 0)
    assert find(text, "ma") == at("ma ")


def test_the_find_bar_switches_it(tmp_path):
    from test_word import ENTER, ctrl, text
    doc = "má ma".encode()
    find = ctrl("f") + "ma"
    esc = "\x1f"
    assert text(tmp_path, find + ENTER + esc + "X", doc) == "má X"
    assert text(tmp_path, find + ctrl("d") + ENTER + esc + "X", doc) == "X ma"
    assert text(tmp_path, find + ctrl("d") + ctrl("d") + ENTER + esc + "X", doc) == "má X"
    # replace all follows the switch, only while it is on
    everything = ctrl("h") + "ma" + "\t" + "me" + ctrl("a") + esc
    assert text(tmp_path, everything, doc) == "má me"
    assert text(tmp_path, ctrl("h") + ctrl("d") + "ma\tme" + ctrl("a") + esc, doc) == "me me"
