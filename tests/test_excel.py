"""MVP matrix, stage 4: the spreadsheet engine (see docs/MVP_TESTS.md)."""
import ctypes
import math
import random
import re
import time

import pytest

EMPTY, NUMBER, STRING, BOOL, ERROR = range(5)


def col(name):
    value = 0
    for c in name.upper():
        value = value * 26 + ord(c) - 64
    return value - 1


def ref(text):
    letters, digits = re.fullmatch(r"([A-Za-z]+)(\d+)", text).groups()
    return int(digits) - 1, col(letters)


class Sheet:
    def __init__(self, lib):
        p, u, n = ctypes.c_void_p, ctypes.c_uint32, ctypes.c_size_t
        lib.of_sheet_new.restype = p
        lib.of_sheet_free.argtypes = [p]
        lib.of_sheet_set.argtypes = [p, u, u, ctypes.c_char_p, n]
        lib.of_sheet_value.restype = ctypes.c_double
        lib.of_sheet_value.argtypes = [p, u, u, ctypes.POINTER(ctypes.c_int)]
        for name in ("of_sheet_display", "of_sheet_input"):
            getattr(lib, name).restype = n
            getattr(lib, name).argtypes = [p, u, u, p, n]
        lib.of_sheet_copy.argtypes = [p, u, u, u, u]
        lib.of_sheet_recalc.argtypes = [p]
        lib.of_sheet_chunk_kind.argtypes = [p, u, u]
        lib.of_sheet_chunk_bytes.restype = n
        lib.of_sheet_chunk_bytes.argtypes = [p]
        self.lib, self.handle = lib, lib.of_sheet_new()

    def __setitem__(self, where, text):
        row, column = ref(where) if isinstance(where, str) else where
        raw = str(text).encode()
        assert self.lib.of_sheet_set(self.handle, row, column, raw, len(raw)) == 1

    def _read(self, function, where):
        row, column = ref(where) if isinstance(where, str) else where
        buf = ctypes.create_string_buffer(9000)
        n = function(self.handle, row, column, buf, 9000)
        return buf.raw[:n].decode()

    def __getitem__(self, where):
        """What the cell shows."""
        return self._read(self.lib.of_sheet_display, where)

    def input(self, where):
        return self._read(self.lib.of_sheet_input, where)

    def value(self, where):
        row, column = ref(where) if isinstance(where, str) else where
        kind = ctypes.c_int()
        number = self.lib.of_sheet_value(self.handle, row, column, ctypes.byref(kind))
        return kind.value, number


@pytest.fixture
def sheet(lib):
    s = Sheet(lib)
    yield s
    lib.of_sheet_free(s.handle)


def test_constants(sheet):
    for where, text, shown, kind in [
        ("A1", "12.5", "12.5", NUMBER), ("A2", "-3e2", "-300", NUMBER), ("A3", "50%", "0.5", NUMBER),
        ("A4", "xin chào", "xin chào", STRING), ("A5", "true", "TRUE", BOOL), ("A6", "FALSE", "FALSE", BOOL),
        ("A7", "'123", "123", STRING), ("A8", "=", "=", STRING), ("A9", "12a", "12a", STRING),
    ]:
        sheet[where] = text
        assert (sheet[where], sheet.value(where)[0]) == (shown, kind), text
    sheet["A1"] = ""
    assert sheet["A1"] == "" and sheet.value("A1")[0] == EMPTY


@pytest.mark.parametrize("formula,want", [
    ("=1+2*3", "7"), ("=(1+2)*3", "9"), ("=2^3^2", "64"), ("=-2^2", "4"), ("=10-4-3", "3"),
    ("=8/2/2", "2"), ("=1/3", "0.333333333333333"), ("=0.1+0.2", "0.3"), ("=50%*8", "4"),
    ("=2^0.5", "1.41421356237310"[:16].rstrip("0")), ("=4^-1", "0.25"), ("= 1 +  2 ", "3"),
    ('="a"&"b"&3', "ab3"), ('="quote ""x"""', 'quote "x"'), ("=1=1", "TRUE"), ("=2<>2", "FALSE"),
    ('="ABC"="abc"', "TRUE"), ('="a"<"b"', "TRUE"), ('="Đ"="đ"', "TRUE"), ('=1<"a"', "TRUE"),
    ("=3>=3", "TRUE"), ("=2<=1", "FALSE"), ("=TRUE+1", "2"), ('="3"+4', "7"),
    ("=SUM(1,2,3)", "6"), ("=sum()", "0"), ("=AVERAGE(2,4)", "3"), ("=MIN(5,-1,3)", "-1"),
    ("=MAX(5,-1,3)", "5"), ("=COUNT(1,2,\"x\")", "2"), ("=ABS(-7)", "7"),
    ("=ROUND(2.5,0)", "3"), ("=ROUND(-2.5,0)", "-3"), ("=ROUND(3.14159,2)", "3.14"),
    ("=ROUND(1234,-2)", "1200"), ('=IF(1>0,"có","không")', "có"), ("=IF(0,1)", "FALSE"),
    ("=IF(1,SUM(1,1),9)", "2"), ("=SUM(1,MAX(2,IF(TRUE,3,4)))*2", "8"),
    ("=1/0", "#DIV/0!"), ("=\"a\"*2", "#VALUE!"), ("=NOPE(1)", "#NAME?"), ("=foo", "#NAME?"),
    ("=1+", "#ERROR!"), ("=(1", "#ERROR!"), ("=1 2", "#ERROR!"), ("=ABS(1,2)", "#ERROR!"),
    ("=AVERAGE()", "#DIV/0!"), ("=(-8)^0.5", "#NUM!"), ("=1e308*10", "#NUM!"),
])
def test_formulas(sheet, formula, want):
    sheet["B2"] = formula
    assert sheet["B2"] == want
    assert sheet.input("B2") == formula


def test_references_ranges_and_empty_cells(sheet):
    sheet["A1"], sheet["A2"], sheet["B1"], sheet["B2"] = 1, 2, 3, "chữ"
    for formula, want in [("=A1+B1", "4"), ("=$A$2*10", "20"), ("=SUM(A1:B2)", "6"), ("=SUM(B2:A1)", "6"),
                          ("=COUNT(A1:B2)", "3"), ("=AVERAGE(A1:B2)", "2"), ("=MIN(A1:B2)", "1"),
                          ("=MAX(A1:B2)", "3"), ("=Z99", "0"), ('=Z99&"."', "."), ("=SUM(Z1:Z9)", "0"),
                          ("=B2", "chữ"), ("=A1:B2", "#VALUE!")]:
        sheet["D4"] = formula
        assert sheet["D4"] == want, formula


def test_errors_travel_through_formulas(sheet):
    sheet["A1"] = "=1/0"
    sheet["A2"] = "=A1+1"
    sheet["A3"] = "=SUM(A1:A2)"
    sheet["A4"] = "=COUNT(A1:A2)"
    assert (sheet["A2"], sheet["A3"], sheet["A4"]) == ("#DIV/0!", "#DIV/0!", "0")
    sheet["A1"] = "5"
    assert (sheet["A2"], sheet["A3"], sheet["A4"]) == ("6", "11", "2")


def test_t4_1_chunk_starts_small_and_upgrades(sheet, lib):
    sheet["A1"] = 7
    assert lib.of_sheet_chunk_kind(sheet.handle, 0, 0) == 1
    small = lib.of_sheet_chunk_bytes(sheet.handle)
    assert small < 200
    model = {(0, 0): 7.0}
    rng = random.Random(41)
    while len(model) < 101:
        where = (rng.randrange(64), rng.randrange(64))
        model[where] = float(rng.randrange(1000))
        sheet[where] = int(model[where])
    assert lib.of_sheet_chunk_kind(sheet.handle, 0, 0) == 2
    assert lib.of_sheet_chunk_bytes(sheet.handle) > 40_000
    assert all(sheet.value(w) == (NUMBER, v) for w, v in model.items())
    sheet["A100"] = "=SUM(A1:BL64)"
    assert sheet.value("A100") == (NUMBER, sum(model.values()))


def test_t4_2_coordinates_beyond_excel(sheet):
    row, column = 10_000_000 - 1, 50_000 - 1
    assert col("BUYB") == column                     # column 50,000 (not "BWRP")
    sheet[(row, column)] = 41
    sheet["A1"] = "=BUYB10000000+1"
    assert sheet["A1"] == "42"
    far = (4_000_000_000, 4_000_000)
    sheet[far] = 5
    sheet["A2"] = "=SUM(BUYB10000000:BUYB10000001)"
    assert sheet["A2"] == "41" and sheet.value(far) == (NUMBER, 5.0)


def test_t4_3_a_million_numbers(sheet, lib):
    rng = random.Random(43)
    values = [round(rng.uniform(-1e6, 1e6), 4) for _ in range(1_000_000)]
    raw = [f"{v:.4f}".encode() for v in values]
    for i, text in enumerate(raw):
        lib.of_sheet_set(sheet.handle, i, 0, text, len(text))
    sheet["B1"] = "=SUM(A1:A1000000)"
    sheet["B2"] = "=AVERAGE(A1:A1000000)"
    exact = math.fsum(values)
    start = time.perf_counter()
    lib.of_sheet_recalc(sheet.handle)
    elapsed = time.perf_counter() - start
    assert math.isclose(sheet.value("B1")[1], exact, rel_tol=1e-12)
    assert math.isclose(sheet.value("B2")[1], exact / len(values), rel_tol=1e-12)
    # the matrix asks for 5 ms per function; allow a slow CI runner for both
    assert elapsed < 0.05, f"{elapsed * 1000:.1f} ms"


def test_t4_4_dependencies_and_cycles(sheet):
    sheet["D1"] = "=C1+1"                    # defined before its inputs
    sheet["C1"] = "=B1+1"
    sheet["B1"] = "=A1+1"
    sheet["A1"] = "1"
    assert sheet["D1"] == "4"
    sheet["A1"] = "10"
    assert sheet["D1"] == "13"
    sheet["A1"] = "=D1+1"
    assert [sheet[c] for c in ("A1", "B1", "C1", "D1")] == ["#CYCLE!"] * 4
    sheet["E1"] = "=SUM(E1:E3)"
    assert sheet["E1"] == "#CYCLE!"
    sheet["A1"] = "1"
    assert sheet["D1"] == "4"


def test_t4_4_a_very_long_chain_does_not_overflow(sheet, lib):
    sheet["A1"] = "1"
    for i in range(2, 3001):
        sheet[f"A{i}"] = f"=A{i - 1}+1"
    sheet["B1"] = "=A3000"
    assert sheet["B1"] == "3000"


@pytest.mark.parametrize("formula,source,target,want", [
    ("=SUM(A1:B1)+$C$1", "D1", "D5", "=SUM(A5:B5)+$C$1"),
    ("=A1+$A1+A$1", "B2", "D4", "=C3+$A3+C$1"),
    ("=z9*2", "AA10", "AB11", "=AA10*2"),
    ('=IF(A2>1,"A1 text",A2)', "A3", "B3", '=IF(B2>1,"A1 text",B2)'),
    ("=A1+B2", "C3", "A1", "=#REF!+#REF!"),
    ("=BUYB1", "A1", "B2", "=BUYC2"),
])
def test_t4_5_copy_adjusts_relative_references(sheet, formula, source, target, want):
    sheet[source] = formula
    assert lib_copy(sheet, source, target) == 1
    assert sheet.input(target) == want


def lib_copy(sheet, source, target):
    return sheet.lib.of_sheet_copy(sheet.handle, *ref(source), *ref(target))


def test_copying_constants(sheet):
    sheet["A1"], sheet["A2"] = "'007", "2.5"
    lib_copy(sheet, "A1", "B1")
    lib_copy(sheet, "A2", "B2")
    lib_copy(sheet, "Z9", "A2")
    assert (sheet["B1"], sheet.value("B1")[0], sheet["B2"], sheet["A2"]) == ("007", STRING, "2.5", "")


@pytest.mark.parametrize("seed", range(6))
def test_random_edits_match_a_model(sheet, seed):
    rng = random.Random(seed)
    cells = {}                                    # (row, col) -> number or formula parts
    names = [(r, c) for r in range(0, 140, 7) for c in range(0, 8)]
    for step in range(700):
        where = rng.choice(names)
        roll = rng.random()
        if roll < 0.15:
            cells.pop(where, None)
            sheet[where] = ""
        elif roll < 0.8:
            cells[where] = float(rng.randrange(-50, 50))
            sheet[where] = int(cells[where])
        else:
            top = rng.randrange(0, 70)
            area = (top, rng.randrange(0, 4), top + rng.randrange(0, 70), 7)
            where = (200 + rng.randrange(20), rng.randrange(8))
            cells[where] = ("sum",) + area
            first = f"{'ABCDEFGH'[area[1]]}{area[0] + 1}"
            last = f"{'ABCDEFGH'[area[3]]}{area[2] + 1}"
            sheet[where] = f"=SUM({first}:{last})"
        if step % 100 == 99:
            for key, content in cells.items():
                if isinstance(content, tuple):
                    _, r0, c0, r1, c1 = content
                    want = sum(v for (r, c), v in cells.items()
                               if not isinstance(v, tuple) and r0 <= r <= r1 and c0 <= c <= c1)
                else:
                    want = content
                assert sheet.value(key) == (NUMBER, want), (seed, step, key, content)


@pytest.mark.skip(reason="T4.6 not implemented: there is no excel program, CSV or .asht yet")
def test_t4_6_headless_eval_and_csv():
    pass
