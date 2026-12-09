"""COUNTA, AND, OR, CONCAT, VLOOKUP and XLOOKUP."""
import random
import time

import pytest

from test_excel import sheet  # noqa: F401


def fill(sheet, rows, top=1, left="A"):
    for r, row in enumerate(rows):
        for c, value in enumerate(row):
            if value != "":
                sheet[f"{chr(ord(left) + c)}{top + r}"] = value


def check(sheet, cases):
    for formula, want in cases:
        sheet["H20"] = formula
        assert sheet["H20"] == want, formula
        assert sheet.input("H20") == formula


def test_counta_and_or_concat(sheet):  # noqa: F811
    fill(sheet, [[1, "chữ", ""], ["=1/0", "TRUE", '=""'], [0, "", ""]])
    check(sheet, [
        ("=COUNTA(A1:C3)", "6"), ("=COUNTA(A1,C1,\"x\",5)", "3"), ("=COUNTA(D1:F9)", "0"),
        ("=AND(TRUE,1,2>1)", "TRUE"), ("=AND(1,0)", "FALSE"), ("=OR(0,FALSE)", "FALSE"),
        ("=OR(0,1)", "TRUE"), ("=AND(A1,B1)", "TRUE"),             # text in a cell is skipped
        ("=AND(A1:C1,A3)", "FALSE"), ("=OR(C1:C1)", "#VALUE!"), ('=AND("x")', "#VALUE!"),
        ("=OR(A1:A3)", "#DIV/0!"), ("=AND()", "#ERROR!"),
        ('=CONCAT("a","b",3)', "ab3"), ("=CONCAT(A1:C1,B2)", "1chữTRUE"), ("=CONCAT(A1:A2)", "#DIV/0!"),
        ("=CONCAT(D1:E9)", ""), ('=CONCAT(B1," ",B1)&"!"', "chữ chữ!"),
    ])


def test_huge_sparse_ranges_are_quick(sheet):  # noqa: F811
    fill(sheet, [[1], [2]])
    sheet[(999999, 16000)] = "xa"                     # one cell far away
    sheet[(500000, 3)] = "giữa"
    started = time.monotonic()
    check(sheet, [("=COUNTA(A1:A4000000000)", "2"), ("=COUNTA(B21:XFD1048576)", "2"),
                  ('=CONCAT(B21:XFD1048576)', "giữaxa"),
                  ('=XLOOKUP("giữa",D1:D900000,D1:D900000)', "giữa"),
                  ('=VLOOKUP("giữa",D1:E900000,1,FALSE)', "giữa")])
    assert time.monotonic() - started < 5


TABLE = [["SP1", "Bút", 5000], ["SP2", "Vở", 12000], ["SP3", "Thước", ""], ["SP5", "Tẩy", 3000]]
SCORES = [[0, "Kém"], [5, "Trung bình"], [8, "Giỏi"]]


def test_vlookup(sheet):  # noqa: F811
    fill(sheet, TABLE)
    fill(sheet, SCORES, top=10)
    check(sheet, [
        ('=VLOOKUP("SP2",A1:C4,2,FALSE)', "Vở"), ('=VLOOKUP("sp2",$A$1:$C$4,3,0)', "12000"),
        ('=VLOOKUP("SP4",A1:C4,2,FALSE)', "#N/A"), ('=VLOOKUP("SP3",A1:C4,3,FALSE)', "0"),
        ('=VLOOKUP("SP1",A1:C4,4,FALSE)', "#REF!"), ('=VLOOKUP("SP1",A1:C4,0,FALSE)', "#VALUE!"),
        ("=VLOOKUP(6,A10:B12,2)", "Trung bình"), ("=VLOOKUP(8,A10:B12,2,TRUE)", "Giỏi"),
        ("=VLOOKUP(100,A10:B12,2)", "Giỏi"), ("=VLOOKUP(-1,A10:B12,2)", "#N/A"),
        ('=VLOOKUP("6",A10:B12,2)', "#N/A"),                      # text never matches a number
        ('=VLOOKUP("SP1",A1,1)', "#VALUE!"), ("=VLOOKUP(1/0,A1:C4,2)", "#DIV/0!"),
        ('=VLOOKUP("SP5",A1:C4000000,2,FALSE)', "Tẩy"), ('=VLOOKUP("x",A1:C4)', "#ERROR!"),
        ('=VLOOKUP("SP1",A1:C4,3,FALSE)*2', "10000"),
    ])


def test_xlookup(sheet):  # noqa: F811
    fill(sheet, TABLE)
    fill(sheet, [["a", "b", "c"], [1, 2, 3]], top=10)
    check(sheet, [
        ('=XLOOKUP("Vở",B1:B4,A1:A4)', "SP2"), ('=XLOOKUP("SP5",A1:A4,C1:C4)', "3000"),
        ('=XLOOKUP("SP9",A1:A4,B1:B4)', "#N/A"), ('=XLOOKUP("SP9",A1:A4,B1:B4,"không có")', "không có"),
        ('=XLOOKUP("c",A10:C10,A11:C11)', "3"), ('=XLOOKUP("SP1",A1:A4,B1:B3)', "#VALUE!"),
        ('=XLOOKUP("SP1",A1:B4,B1:B4)', "#VALUE!"), ('=XLOOKUP("SP3",A1:A4,C1:C4)', "0"),
    ])


def test_lookups_follow_changes_and_formulas(sheet):  # noqa: F811
    sheet["D1"] = '=XLOOKUP("k",A1:A3,B1:B3,"-")'
    sheet["E1"] = "=VLOOKUP(\"k\",A1:B3,2,FALSE)"
    assert (sheet["D1"], sheet["E1"]) == ("-", "#N/A")
    sheet["A2"] = '="k"'                     # the key itself is computed
    sheet["B2"] = "=10*C1"
    sheet["C1"] = 7
    assert (sheet["D1"], sheet["E1"]) == ("70", "70")
    sheet["C1"] = 8
    assert (sheet["D1"], sheet["E1"]) == ("80", "80")
    sheet["C1"] = "=D1"                      # a circle through a lookup
    assert sheet["D1"] == "#CYCLE!"


@pytest.mark.parametrize("seed", range(3))
def test_random_lookups_against_python(sheet, seed):  # noqa: F811
    rng = random.Random(seed)
    keys = sorted(rng.sample(range(500), 60))
    for i, key in enumerate(keys):
        sheet[f"A{i + 1}"], sheet[f"B{i + 1}"] = key, key * 3 + 1
    for _ in range(80):
        want = rng.randrange(-5, 520)
        exact = str(want * 3 + 1) if want in keys else "#N/A"
        below = [k for k in keys if k <= want]
        check(sheet, [
            (f"=VLOOKUP({want},A1:B60,2,FALSE)", exact),
            (f"=XLOOKUP({want},A1:A60,B1:B60)", exact),
            (f"=VLOOKUP({want},A1:B60,2)", str(below[-1] * 3 + 1) if below else "#N/A"),
        ])
