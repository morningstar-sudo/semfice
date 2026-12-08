"""The official Unicode 16.0 conformance cases for grapheme clusters."""
import ctypes
import os

import pytest

from conftest import ROOT

TABLE = os.path.join(ROOT, "assets", "unicode", "grapheme.bin")


def cases():
    with open(os.path.join(ROOT, "tests", "data", "GraphemeBreakTest.txt"), encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#")[0].strip()
            if not line:
                continue
            clusters = [c.split() for c in line.split("÷") if c.strip()]
            yield ["".join(chr(int(h, 16)) for h in c if h != "×") for c in clusters]


@pytest.fixture
def grapheme(lib):
    p, n = ctypes.c_void_p, ctypes.c_size_t
    lib.of_grapheme_set_table.argtypes = [p, n]
    for name in ("of_grapheme_next", "of_grapheme_prev"):
        getattr(lib, name).restype = n
        getattr(lib, name).argtypes = [ctypes.c_char_p, n, n]
    with open(TABLE, "rb") as fh:
        data = fh.read()
    table = ctypes.create_string_buffer(data, len(data))
    assert lib.of_grapheme_set_table(table, len(data)) == 1
    yield lib
    lib.of_grapheme_set_table(None, 0)


def test_unicode_conformance(grapheme):
    count = 0
    for clusters in cases():
        raw = "".join(clusters).encode("utf-8", "surrogatepass")
        if any(0xD800 <= ord(c) <= 0xDFFF for c in "".join(clusters)):
            continue
        want = [0]
        for c in clusters:
            want.append(want[-1] + len(c.encode()))
        got = [0]
        while got[-1] < len(raw):
            got.append(grapheme.of_grapheme_next(raw, len(raw), got[-1]))
        assert got == want, [hex(ord(c)) for c in "".join(clusters)]
        for before, pos in zip(want, want[1:]):
            assert grapheme.of_grapheme_prev(raw, len(raw), pos) == before, clusters
        count += 1
    assert count > 700


def test_without_a_table_code_points_are_used(grapheme):
    grapheme.of_grapheme_set_table(None, 0)
    raw = "e\u0301x".encode()
    assert grapheme.of_grapheme_next(raw, len(raw), 0) == 1
    assert grapheme.of_grapheme_prev(raw, len(raw), 3) == 1


def test_damaged_tables_are_rejected(grapheme):
    with open(TABLE, "rb") as fh:
        data = fh.read()
    for bad in (data[:100], b"XXXX" + data[4:], data[:8] + b"\xff\xff" + data[10:], data[:-1]):
        buf = ctypes.create_string_buffer(bad, len(bad))
        assert grapheme.of_grapheme_set_table(buf, len(bad)) == 0
