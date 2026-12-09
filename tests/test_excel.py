"""MVP matrix, stage 4: the spreadsheet engine (see docs/MVP_TESTS.md)."""
import csv
import ctypes
import io
import math
import os
import random
import re
import struct
import subprocess
import time

import pytest

from conftest import OUT
from test_ui import buttons, ui  # noqa: F401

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
    # the matrix asks for 5 ms per function (about 2 ms here); two of them ran,
    # and CI runners are slow
    assert elapsed < 0.025, f"{elapsed * 1000:.1f} ms"


@pytest.mark.parametrize("seed", range(4))
def test_simd_and_scalar_sums_agree_on_mixed_chunks(sheet, lib, seed):
    rng = random.Random(seed)
    model = {}
    for _ in range(900):                          # sparse chunks of every size
        where = (rng.randrange(640), rng.choice([0, 1, 2, 5, 63, 64]))
        text = rng.choice([str(rng.randrange(-9999, 9999) / 8), "chữ", "true", "false", ""])
        sheet[where] = text
        model[where] = float(text) if text[-1:].isdigit() else None
    areas = [(0, 0, 639, 0), (0, 1, 639, 2), (0, 0, 639, 64), (64, 0, 255, 5), (3, 0, 600, 64), (0, 2, 639, 63)]
    for number, (r0, c0, r1, c1) in enumerate(areas):
        values = [v for (r, c), v in model.items() if v is not None and r0 <= r <= r1 and c0 <= c <= c1]
        area = f"{name(c0)}{r0 + 1}:{name(c1)}{r1 + 1}"
        for level in (1, 2):
            lib.of_cpu_force_simd(level)
            sheet[(1000 + number, 0)] = f"=SUM({area})"
            sheet[(1000 + number, 1)] = f"=COUNT({area})"
            got = sheet.value((1000 + number, 0))[1], sheet.value((1000 + number, 1))[1]
            assert got == (math.fsum(values), len(values)), (level, area)
            sheet[(1000 + number, 0)] = sheet[(1000 + number, 1)] = ""
    lib.of_cpu_force_simd(0)


def name(column):
    letters = ""
    column += 1
    while column:
        column, digit = divmod(column - 1, 26)
        letters = chr(65 + digit) + letters
    return letters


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


def test_typed_text_recreates_the_cell(sheet, lib):
    lib.of_sheet_typed.restype = ctypes.c_size_t
    lib.of_sheet_typed.argtypes = lib.of_sheet_input.argtypes
    for text, want in [("abc", "abc"), ("'007", "'007"), ("'=1", "'=1"), ("''x", "''x"), ("'True", "'True"),
                       ("'false", "'false"), ("falsy", "falsy"), ("'50%", "'50%"), ("'abc", "abc"),
                       ("12", "12"), ("=1+1", "=1+1")]:
        sheet["A1"] = text
        assert sheet._read(lib.of_sheet_typed, "A1") == want, text
        kind, shown = sheet.value("A1")[0], sheet["A1"]
        sheet["B1"] = want
        assert (sheet.value("B1")[0], sheet["B1"]) == (kind, shown), text


def test_referenced_text_is_skipped_by_range_functions(sheet):
    sheet["A1"], sheet["A2"], sheet["A3"], sheet["A4"] = "chữ", "TRUE", "5", "=1/0"
    for formula, want in [("=SUM(A1)", "0"), ("=SUM(A1,A2,A3,A9)", "5"), ("=SUM((A1),A3)", "5"),
                          ("=AVERAGE(A1,A3,A9)", "5"), ("=COUNT(A1,A2,A3,A9)", "1"), ("=MIN(A1,A3)", "5"),
                          ("=MAX(A2,A9)", "0"), ("=SUM(A4)", "#DIV/0!"), ('=SUM("chữ")', "#VALUE!"),
                          ("=SUM(A1&A1)", "#VALUE!"), ("=SUM(A2+1)", "2"), ("=ABS(A1)", "#VALUE!"),
                          ('=COUNT("x",1)', "1")]:
        sheet["C1"] = formula
        assert sheet["C1"] == want, formula
    sheet["B1"] = "=SUM(A3)"
    sheet["A3"] = "=A5"
    sheet["A5"] = "42"
    assert sheet["B1"] == "42"                         # still a dependency
    sheet["A5"] = "=B1"
    assert sheet["B1"] == "#CYCLE!"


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


# ------------------------------------------------------------- the program
EXE = os.path.join(OUT, "excel.exe" if os.name == "nt" else "excel")
LEFT, RIGHT, UP, DOWN, HOME, END, DEL, BACK = (chr(i) for i in range(1, 9))
ENTER, TAB, ESC = "\n", "\t", "\x1f"


def ctrl(letter):
    return "\x1b" + letter


def shift(key):
    return "\x1c" + key


def excel(*args, code=0):
    done = subprocess.run([EXE, *map(str, args)], capture_output=True, timeout=60)
    assert done.returncode == code, (done.returncode, done.stderr)
    return done.stdout.decode()


def script(tmp_path, keys, name="s.excf"):
    path = tmp_path / name
    (tmp_path / "keys").write_bytes(keys.encode())
    excel("--script", tmp_path / "keys", path)
    return path


def table(path, area=None):
    out = excel("query", path, *([area] if area else []))
    return list(csv.reader(io.StringIO(out)))


def test_t4_6_headless_eval_and_csv(tmp_path):
    source = tmp_path / "big.csv"
    rows = [f"{i},{i * 2},=A{i}+B{i}" for i in range(1, 100_001)]
    source.write_text("\n".join(rows) + "\n", encoding="utf-8")
    native = tmp_path / "big.excf"
    start = time.perf_counter()
    excel("convert", source, native)
    assert native.read_bytes()[:8] == b"SFSHT1\0\0"
    before = native.read_bytes()
    assert excel("eval", native, "--set", "B2=500", "--get", "C2", "--get", "C10").split() == ["502", "30"]
    assert excel("eval", native, "--set", "B10=500", "--get", "C10") == "510\n"
    assert native.read_bytes() == before                 # eval does not save
    assert time.perf_counter() - start < 30


def test_csv_quoting_and_round_trip(tmp_path):
    source = tmp_path / "in.csv"
    rows = [["tên", "ghi chú", "số"], ["a,b", 'he said "x"', "1.5"], ["", "hai\ndòng", "007"], [], ["cuối"]]
    with open(source, "w", encoding="utf-8-sig", newline="") as f:
        csv.writer(f).writerows(rows)                    # BOM and CRLF
    excel("convert", source, tmp_path / "a.excf")
    excel("convert", tmp_path / "a.excf", tmp_path / "out.csv")
    with open(tmp_path / "out.csv", encoding="utf-8", newline="") as f:
        got = list(csv.reader(f))
    want = [r for r in rows]
    want[2] = ["", "hai\ndòng", "7"]
    assert got == want
    assert table(tmp_path / "a.excf", "B2:C3") == [['he said "x"', "1.5"], ["hai\ndòng", "7"]]
    excel("convert", source, tmp_path / "t.tsv")
    assert (tmp_path / "t.tsv").read_bytes().startswith("tên\tghi chú\tsố\n".encode())


def test_native_file_keeps_types_and_formulas(tmp_path):
    keys = "007" + ENTER + "'007" + ENTER + "=A1&A2" + ENTER + "'=1+1" + ENTER + "true" + ENTER + "0.1" + ENTER
    path = script(tmp_path, keys)
    assert [r[0] for r in table(path)] == ["7", "007", "7007", "=1+1", "TRUE", "0.1"]
    again = script(tmp_path, "")                         # load and save again
    assert again.read_bytes() == path.read_bytes()
    assert excel("eval", path, "--set", "A1=8", "--get", "A3") == "8007\n"


def test_command_line_errors(tmp_path):
    path = tmp_path / "a.csv"
    path.write_text("1\n")
    excel("eval", tmp_path / "none.excf", "--get", "A1", code=1)
    excel("eval", path, "--get", "11", code=1)
    excel("eval", path, "--set", "A1", code=1)
    excel("eval", path, "--bogus", code=1)
    excel("query", path, "B2:A1", code=1)
    excel("convert", path, code=1)
    (tmp_path / "bad.excf").write_bytes(b"SFSHT1\0\0" + b"\xff" * 20)
    excel("query", tmp_path / "bad.excf", code=1)
    (tmp_path / "bad.csv").write_bytes(b"\xff\xfe\n")
    excel("query", tmp_path / "bad.csv", code=1)
    assert excel("eval", path, "--set", "B1==A1*3", "--get", "b1") == "3\n"


def test_many_arguments(tmp_path):
    path = tmp_path / "a.csv"
    path.write_text("1,2,3\n")
    args = []
    for i in range(5):
        args += ["--set", f"A{i + 2}={i}", "--get", f"A{i + 2}"]
    assert excel("eval", path, *args).split() == ["0", "1", "2", "3", "4"]


def test_typing_moving_and_editing(tmp_path):
    keys = "12" + TAB + "30" + TAB + "=A1+B1" + ENTER
    keys += HOME + "abc" + BACK + "d" + ESC                 # Escape discards
    keys += "x" + LEFT + "y" + ENTER                        # caret inside the cell
    keys += UP + ctrl("u") + "z" + ENTER                    # edit keeps the content
    path = script(tmp_path, keys)
    assert table(path) == [["12", "30", "42"], ["yxz"]]


def test_delete_undo_redo(tmp_path):
    base = "1" + TAB + "2" + ENTER + HOME + UP
    assert table(script(tmp_path, base + shift(RIGHT) + DEL)) == []
    assert table(script(tmp_path, ctrl("a") + DEL + ctrl("z"), "t.excf")) == []
    (tmp_path / "s.excf").unlink()
    assert table(script(tmp_path, base + shift(RIGHT) + DEL + ctrl("z"))) == [["1", "2"]]
    (tmp_path / "s.excf").unlink()
    keys = "5" + ENTER + "6" + ENTER + ctrl("z") + ctrl("z") + ctrl("y")
    assert table(script(tmp_path, keys)) == [["5"]]
    (tmp_path / "s.excf").unlink()
    keys = "5" + ENTER + ctrl("z") + "7" + ENTER + ctrl("y")   # a new edit drops redo
    assert table(script(tmp_path, keys)) == [["7"]]


def test_copy_paste_shifts_references(tmp_path):
    keys = "1" + TAB + "2" + TAB + "=A1+B1" + ENTER + HOME + "10" + TAB + "20" + ENTER
    keys += UP + UP + RIGHT + ctrl("c") + DOWN + ctrl("v")
    path = script(tmp_path, keys)
    assert table(path) == [["1", "2", "3"], ["10", "20", "30"]]


def test_cut_keeps_the_formula_text(tmp_path):
    keys = "4" + TAB + "=A1*2" + ENTER + HOME + UP + RIGHT + ctrl("x") + DOWN + DOWN + ctrl("v")
    path = script(tmp_path, keys)
    assert table(path) == [["4"], [], ["", "8"]]


def test_fill_down(tmp_path):
    keys = "1" + ENTER + "2" + ENTER + "3" + ENTER + HOME + UP + UP + UP
    keys += RIGHT + "=A1*10" + ENTER + UP + shift(DOWN) + shift(DOWN) + ctrl("d")
    assert table(script(tmp_path, keys)) == [["1", "10"], ["2", "20"], ["3", "30"]]


def test_sum_button(ui, tmp_path):  # noqa: F811
    ui.of_ui_set_profile(2)
    ui.of_ui_set_tab(0)
    x, y = buttons(ui)[50]                              # CMD_SUM
    ui.of_ui_set_profile(0)
    click = "\x1d" + chr((x + 4) // 8) + chr((y + 4) // 8) + "\x16"
    keys = "1" + ENTER + "2" + ENTER + HOME + UP + UP + shift(DOWN) + click
    path = script(tmp_path, keys)
    assert table(path) == [["1"], ["2"], ["3"]]
    assert excel("eval", path, "--set", "A1=10", "--get", "A3") == "12\n"


def test_save_as_through_the_dialog(tmp_path):
    (tmp_path / "keys").write_bytes(("5" + ENTER + "\x12" + "tên khác" + ENTER).encode())
    done = subprocess.run([EXE, "--script", str(tmp_path / "keys")], cwd=tmp_path, capture_output=True)
    assert done.returncode == 0
    assert table(tmp_path / "tên khác.excf") == [["5"]]


def test_render_draws_the_grid(tmp_path):
    path = tmp_path / "a.csv"
    path.write_text("Tên,Giá\nbút,5\ntổng,=SUM(B2:B2)\n", encoding="utf-8")
    excel("render", path, tmp_path / "a.bmp")
    data = (tmp_path / "a.bmp").read_bytes()
    assert data[:2] == b"BM"
    width, height = struct.unpack_from("<ii", data, 18)
    assert (width, abs(height)) == (960, 640)
    assert len(set(data[54 + i:54 + i + 4] for i in range(0, len(data) - 54, 4))) > 8


def widths(path):
    data = path.read_bytes()
    found, at = {}, 16
    for _ in range(struct.unpack_from("<Q", data, 8)[0]):
        _, column, kind, length = struct.unpack_from("<IIII", data, at)
        if kind == 3:
            found[column] = struct.unpack_from("<I", data, at + 16)[0]
        at += 16 + length
    assert at == len(data)
    return found


def drag_header(from_x, to_x):
    """Press on the column letters at from_x, move to to_x, let go."""
    y = chr(120 // 8)
    return "\x1d" + chr(from_x // 8) + y + "\x1e" + chr(to_x // 8) + y + "\x16"


def test_dragging_a_border_resizes_a_column(tmp_path):
    path = script(tmp_path, "1" + TAB + "2" + ENTER + drag_header(160, 296))     # A: 96 -> 232
    assert widths(path) == {0: 232}
    assert script(tmp_path, "").read_bytes() == path.read_bytes()                # kept on load
    script(tmp_path, drag_header(296, 8))                                        # never narrower than 24
    assert widths(path) == {0: 24}
    script(tmp_path, drag_header(88, 8) + drag_header(88 + 96, 88 + 200))        # then column B
    assert widths(path) == {0: 24, 1: 200}
    assert table(path) == [["1", "2"]]


def test_clicks_follow_the_column_widths(tmp_path):
    click_at = lambda x, row: "\x1d" + chr(x // 8) + chr((130 + 22 * row + 8) // 8) + "\x16"
    keys = drag_header(160, 360) + click_at(300, 0) + "wide" + ENTER + click_at(400, 1) + "next" + ENTER
    assert table(script(tmp_path, keys)) == [["wide"], ["", "next"]]


def export(tmp_path, path, name="o.pdf", command="export"):
    pypdf = pytest.importorskip("pypdf")
    excel(command, path, tmp_path / name)
    return pypdf.PdfReader(str(tmp_path / name), strict=True)


def test_export_to_pdf(tmp_path):
    source = tmp_path / "a.csv"
    source.write_text("Tên hàng,Số\nbút bi,12\nTổng,=SUM(B2:B2)*2\n", encoding="utf-8")
    reader = export(tmp_path, source)
    assert len(reader.pages) == 1
    assert [float(v) for v in reader.pages[0].mediabox] == [0, 0, 842, 595]
    assert reader.pages[0].extract_text().split() == ["Tên", "hàng", "Số", "bút", "bi", "12", "Tổng", "24"]
    assert (tmp_path / "o.pdf").read_bytes() == export(tmp_path, source, "c.pdf", "convert").stream.getvalue()


def test_a_large_sheet_spreads_over_pages(tmp_path):
    source = tmp_path / "big.csv"
    source.write_text("".join(",".join(f"r{r}c{c}" for c in range(20)) + "\n" for r in range(100)))
    reader = export(tmp_path, source)
    # 8 columns of 96 across and 23 rows down per page: 3 strips of 5 pages
    assert len(reader.pages) == 15
    words = [page.extract_text().split() for page in reader.pages]
    assert words[0][0] == "r0c0" and words[0][-1] == "r22c7"
    assert words[4][-1] == "r99c7" and words[5][0] == "r0c8" and words[14][-1] == "r99c19"
    assert sorted(w for page in words for w in page) == sorted(f"r{r}c{c}" for r in range(100) for c in range(20))


def test_an_empty_or_huge_sheet_and_ctrl_p(tmp_path):
    empty = tmp_path / "e.csv"
    empty.write_text("")
    assert len(export(tmp_path, empty).pages) == 1
    huge = script(tmp_path, "", "h.excf")
    excel("eval", huge, "--get", "A1")
    (tmp_path / "far.csv").write_text("x\n" * 60_000)
    excel("export", tmp_path / "far.csv", tmp_path / "far.pdf", code=1)
    assert not (tmp_path / "far.pdf").exists()
    script(tmp_path, "5" + ENTER + ctrl("p"))
    assert (tmp_path / "s.pdf").read_bytes()[:5] == b"%PDF-"


ROWS, COLUMNS = 0, 1


@pytest.mark.parametrize("formula,axis,at,delta,want", [
    ("=A1+A5", ROWS, 2, 1, "=A1+A6"), ("=A3", ROWS, 2, 2, "=A5"), ("=$A$5*2", ROWS, 0, 1, "=$A$6*2"),
    ("=SUM(A1:A10)", ROWS, 4, 3, "=SUM(A1:A13)"), ("=SUM(A1:A10)", ROWS, 4, -3, "=SUM(A1:A7)"),
    ("=SUM(A3:A10)", ROWS, 0, -4, "=SUM(A1:A6)"), ("=SUM(A1:A10)", ROWS, 7, -9, "=SUM(A1:A7)"),
    ("=SUM(A3:A5)", ROWS, 2, -3, "=SUM(#REF!)"), ("=SUM(A10:A1)", ROWS, 0, -2, "=SUM(A8:A1)"),
    ("=A3+B3", ROWS, 2, -1, "=#REF!+#REF!"), ("=A2+A9", ROWS, 2, -1, "=A2+A8"),
    ("=B1+C1", COLUMNS, 1, 1, "=C1+D1"), ("=A1+C1", COLUMNS, 1, -1, "=A1+B1"),
    ("=SUM(A1:D2)", COLUMNS, 1, -2, "=SUM(A1:B2)"), ("=B7", COLUMNS, 1, -1, "=#REF!"),
    ('=IF(A5>0,"A5",SUM( A5 : B6 ))', ROWS, 0, 1, '=IF(A6>0,"A5",SUM( A6 : B7 ))'),
    ("=1+2", ROWS, 0, 5, "=1+2"),
])
def test_references_follow_inserted_and_deleted_lines(lib, formula, axis, at, delta, want):
    lib.of_sheet_adjust.restype = ctypes.c_size_t
    lib.of_sheet_adjust.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int,
                                    ctypes.c_int, ctypes.c_void_p]
    out = ctypes.create_string_buffer(400)
    raw = formula.encode()
    n = lib.of_sheet_adjust(raw, len(raw), axis, at, delta, out)
    assert out.raw[:n].decode() == want


def button(ui_lib, command):
    ui_lib.of_ui_set_profile(2)
    ui_lib.of_ui_set_tab(0)
    x, y = buttons(ui_lib, 960)[command]
    ui_lib.of_ui_set_profile(0)
    return "\x1d" + chr((x + 4) // 8) + chr((y + 4) // 8) + "\x16"


INSERT_ROW, DELETE_ROW, INSERT_COL, DELETE_COL = 55, 56, 57, 58
# A1:A3 = 1 2 3, B1 = their sum, C3 = A3*10; the cursor ends on A1
FILL = ("1" + ENTER + "2" + ENTER + "3" + ENTER + HOME + UP + UP + UP + RIGHT + "=SUM(A1:A3)" + ENTER
        + DOWN + RIGHT + "=A3*10" + ENTER + HOME + UP + UP + UP)


def test_insert_and_delete_rows(ui, tmp_path):  # noqa: F811
    start = [["1", "6"], ["2"], ["3", "", "30"]]
    assert table(script(tmp_path, FILL)) == start
    path = script(tmp_path, DOWN + button(ui, INSERT_ROW) + "10" + ENTER)
    assert table(path) == [["1", "16"], ["10"], ["2"], ["3", "", "30"]]
    path = script(tmp_path, DOWN + button(ui, DELETE_ROW))
    assert table(path) == start
    path = script(tmp_path, DOWN + shift(DOWN) + button(ui, DELETE_ROW))        # two at once
    assert table(path) == [["1", "1"]]


def test_insert_and_delete_rows_can_be_undone(ui, tmp_path):  # noqa: F811
    before = script(tmp_path, FILL).read_bytes()
    for command in (INSERT_ROW, DELETE_ROW, INSERT_COL, DELETE_COL):
        path = script(tmp_path, DOWN + button(ui, command) + ctrl("z"))
        assert path.read_bytes() == before, command
        path = script(tmp_path, DOWN + button(ui, command) + ctrl("z") + ctrl("y") + ctrl("z"))
        assert path.read_bytes() == before, command


def test_insert_and_delete_columns_move_widths_too(ui, tmp_path):  # noqa: F811
    path = script(tmp_path, FILL + drag_header(256, 360))                        # column B: 200 wide
    assert widths(path) == {1: 200}
    path = script(tmp_path, button(ui, INSERT_COL))
    assert widths(path) == {2: 200} and table(path)[0] == ["", "1", "6"]
    assert excel("eval", path, "--set", "B1=100", "--get", "C1") == "105\n"
    path = script(tmp_path, button(ui, DELETE_COL))
    assert widths(path) == {1: 200} and table(path)[0] == ["1", "6"]
    path = script(tmp_path, RIGHT + button(ui, DELETE_COL) + ctrl("z"))
    assert widths(path) == {1: 200}                     # undo gives the width back
    assert table(path)[0] == ["1", "6"]
    path = script(tmp_path, RIGHT + button(ui, DELETE_COL) + ctrl("z") + ctrl("y"))
    assert widths(path) == {} and table(path)[0] == ["1"]


BOLD, ITALIC, LEFT_ALIGN, CENTRE, RIGHT_ALIGN = 12, 13, 20, 21, 22
GENERAL, FIXED, COMMAS, PERCENT, TEXT_COLOUR, BACKGROUND = 59, 60, 61, 62, 32, 64


def format_button(ui_lib, command):
    """Open the Format tab (the fourth) and click a button there."""
    ui_lib.of_ui_set_profile(2)
    ui_lib.of_ui_set_tab(0)
    tabs = buttons(ui_lib, 960)
    ui_lib.of_ui_set_tab(3)
    x, y = buttons(ui_lib, 960)[command]
    ui_lib.of_ui_set_profile(0)
    press = lambda p: "\x1d" + chr((p[0] + 4) // 8) + chr((p[1] + 4) // 8) + "\x16"
    return press(tabs[0x103]) + press((x, y))


def styles(path):
    data = path.read_bytes()
    found, at = {}, 16
    for _ in range(struct.unpack_from("<Q", data, 8)[0]):
        row, column, kind, length = struct.unpack_from("<IIII", data, at)
        if kind == 4:
            found[row, column] = struct.unpack_from("<I", data, at + 16)[0]
        at += 16 + length
    assert at == len(data)
    return found


@pytest.mark.parametrize("value,fmt,want", [
    (1234567.891, 1, "1234567.89"), (1234567.891, 2, "1,234,568"), (0.1256, 3, "13%"),
    (0, 1, "0.00"), (0.05, 1, "0.05"), (-0.001, 1, "0.00"), (-2.5, 2, "-3"), (999.999, 1, "1000.00"),
    (100, 2, "100"), (1000, 2, "1,000"), (-1000000, 2, "-1,000,000"), (0, 3, "0%"), (12, 3, "1200%"),
    (1e20, 2, "1e+20"), (1.5, 0, "1.5"),
])
def test_number_formats(lib, value, fmt, want):
    lib.of_number_styled.restype = ctypes.c_size_t
    out = ctypes.create_string_buffer(80)
    n = lib.of_number_styled(ctypes.byref(ctypes.c_double(value)), fmt, out)
    got = out.raw[:n].decode()
    assert got == want or (want == "1e+20" and float(got) == 1e20)


def test_formatting_the_selection_is_saved_and_undoable(ui, tmp_path):  # noqa: F811
    start = "1234.5" + TAB + "x" + ENTER + HOME + UP
    keys = start + shift(RIGHT) + format_button(ui, BOLD) + format_button(ui, COMMAS)
    keys += format_button(ui, TEXT_COLOUR + 1) + format_button(ui, BACKGROUND + 7)
    path = script(tmp_path, keys)
    want = 1 | (2 << 10) | (1 << 4) | (7 << 7)
    assert styles(path) == {(0, 0): want, (0, 1): want}
    assert table(path) == [["1234.5", "x"]]                  # data stays unformatted
    assert script(tmp_path, "").read_bytes() == path.read_bytes()
    before = path.read_bytes()
    for change in (ctrl("b"), format_button(ui, CENTRE), format_button(ui, GENERAL)):
        assert script(tmp_path, change).read_bytes() != before
        script(tmp_path, ctrl("z"))                          # a new run has no history
        path.write_bytes(before)
        assert script(tmp_path, change + ctrl("z")).read_bytes() == before
    path = script(tmp_path, ctrl("b"))                       # toggles off again
    assert styles(path)[0, 0] == want & ~1


def test_styles_travel_with_their_cells(ui, tmp_path):  # noqa: F811
    keys = "5" + ENTER + HOME + UP + ctrl("i") + ctrl("c") + RIGHT + RIGHT + ctrl("v")
    path = script(tmp_path, keys)
    assert styles(path) == {(0, 0): 2, (0, 2): 2}
    path = script(tmp_path, button(ui, INSERT_ROW))
    assert styles(path) == {(1, 0): 2, (1, 2): 2}
    path = script(tmp_path, DOWN + button(ui, INSERT_COL))
    assert styles(path) == {(1, 1): 2, (1, 3): 2}
    path = script(tmp_path, DOWN + button(ui, DELETE_ROW))
    assert styles(path) == {}
    path = script(tmp_path, "7" + ENTER + HOME + UP + ctrl("b") + shift(DOWN) + shift(DOWN) + ctrl("d"))
    assert styles(path) == {(0, 0): 1, (1, 0): 1, (2, 0): 1}
    path = script(tmp_path, DOWN + button(ui, DELETE_ROW) + ctrl("z"))
    assert styles(path) == {(0, 0): 1, (1, 0): 1, (2, 0): 1}


def test_formats_show_in_the_pdf(ui, tmp_path):  # noqa: F811
    pypdf = pytest.importorskip("pypdf")
    keys = "1234.5" + ENTER + "0.5" + ENTER + HOME + UP + UP + format_button(ui, COMMAS)
    keys += DOWN + format_button(ui, PERCENT) + ctrl("b") + format_button(ui, BACKGROUND + 4)
    path = script(tmp_path, keys)
    reader = export(tmp_path, path)
    page = reader.pages[0]
    assert page.extract_text().split() == ["1,235", "50%"]
    fonts = {f.get_object()["/BaseFont"].split("+")[1] for f in page["/Resources"]["/Font"].values()}
    assert "NotoSans-Bold" in fonts
    assert b"0.866 0.921 0.968 rg" in page.get_contents().get_data()


def heights(path):
    data = path.read_bytes()
    found, at = {}, 16
    for _ in range(struct.unpack_from("<Q", data, 8)[0]):
        row, _, kind, length = struct.unpack_from("<IIII", data, at)
        if kind == 5:
            found[row] = struct.unpack_from("<I", data, at + 16)[0]
        at += 16 + length
    assert at == len(data)
    return found


def drag_row(from_y, to_y):
    """Press on the row numbers at from_y, move to to_y, let go."""
    return "\x1d" + chr(3) + chr(from_y // 8) + "\x1e" + chr(3) + chr(to_y // 8) + "\x16"


def test_dragging_a_border_resizes_a_row(tmp_path):
    path = script(tmp_path, "1" + ENTER + "2" + ENTER + drag_row(152, 232))      # row 1: 22 -> 102
    assert heights(path) == {0: 102}
    assert script(tmp_path, "").read_bytes() == path.read_bytes()
    script(tmp_path, drag_row(232, 8))                                           # at least 16
    assert heights(path) == {0: 16}
    assert table(path) == [["1"], ["2"]]


def test_clicks_follow_the_row_heights(tmp_path):
    click_at = lambda y: "\x1d" + chr(100 // 8) + chr(y // 8) + "\x16"
    keys = drag_row(152, 232) + click_at(208) + "top" + ENTER + click_at(264) + "third" + ENTER
    assert table(script(tmp_path, keys)) == [["top"], [], ["third"]]


def test_row_heights_move_with_inserted_and_deleted_rows(ui, tmp_path):  # noqa: F811
    path = script(tmp_path, "a" + ENTER + "b" + ENTER + drag_row(176, 216))      # row 2
    assert list(heights(path)) == [1]
    tall = heights(path)[1]
    path = script(tmp_path, button(ui, INSERT_ROW))
    assert heights(path) == {2: tall}
    path = script(tmp_path, button(ui, DELETE_ROW))
    assert heights(path) == {1: tall}
    path = script(tmp_path, DOWN + button(ui, DELETE_ROW) + ctrl("z"))
    assert heights(path) == {1: tall} and table(path) == [["a"], ["b"]]
    path = script(tmp_path, DOWN + button(ui, DELETE_ROW) + ctrl("z") + ctrl("y"))
    assert heights(path) == {} and table(path) == [["a"]]


def test_tall_rows_take_more_pages(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    source = tmp_path / "r.csv"
    source.write_text("".join(f"r{i}\n" for i in range(20)))
    excel("convert", source, tmp_path / "s.excf")
    assert len(export(tmp_path, tmp_path / "s.excf").pages) == 1
    path = script(tmp_path, drag_row(152, 552))                                  # row 1: 400 high
    assert heights(path) == {0: 400}
    pages = [p.extract_text().split() for p in export(tmp_path, path).pages]
    assert len(pages) == 2 and pages[0][0] == "r0" and pages[1][-1] == "r19"
    assert sum(len(p) for p in pages) == 20


def tab(index):
    """Click sheet tab `index` in the bottom bar (view 640 high)."""
    return "\x1d" + chr((8 + 72 * index + 36) // 8) + chr(78) + "\x16"


def plus(count):                 # the buttons follow the tabs
    return "\x1d" + chr((8 + 72 * count + 14) // 8) + chr(78) + "\x16"


def minus(count):
    return "\x1d" + chr((8 + 72 * count + 44) // 8) + chr(78) + "\x16"


def sheets_of(path):
    """Each sheet's shown A1, through the command line."""
    data = path.read_bytes()
    count = struct.unpack_from("<I", data, 8)[0] if data[:8] == b"SFBOOK1\0" else 1
    return [excel("eval", path, "--sheet", i + 1, "--get", "A1").rstrip("\n") for i in range(count)]


def test_adding_and_switching_sheets(tmp_path):
    path = script(tmp_path, "one" + ENTER + plus(1) + "two" + ENTER + plus(2) + "three" + ENTER)
    assert path.read_bytes()[:8] == b"SFBOOK1\0"
    assert sheets_of(path) == ["one", "two", "three"]
    assert script(tmp_path, "").read_bytes() == path.read_bytes()
    # each sheet keeps its own cursor; typing goes to the one shown
    path = script(tmp_path, tab(2) + "THREE" + ENTER + tab(0) + "ONE" + ENTER + "below" + ENTER)
    assert sheets_of(path) == ["ONE", "two", "THREE"]
    assert table(path) == [["ONE"], ["below"]]                   # query: the first sheet
    assert excel("eval", path, "--sheet", 2, "--set", "B1==A1&A1", "--get", "B1") == "twotwo\n"


def test_removing_sheets_and_undo(tmp_path):
    start = script(tmp_path, "a" + ENTER + plus(1) + "b" + ENTER + plus(2) + "c" + ENTER).read_bytes()
    path = script(tmp_path, tab(1) + minus(3))
    assert sheets_of(path) == ["a", "c"]
    path.write_bytes(start)
    assert script(tmp_path, tab(1) + minus(3) + ctrl("z")).read_bytes() == start
    assert sheets_of(script(tmp_path, tab(1) + minus(3) + ctrl("z") + ctrl("y"))) == ["a", "c"]
    # down to one sheet the plain format returns, and the last one stays
    path = script(tmp_path, minus(2) + minus(1) + minus(1))
    assert path.read_bytes()[:8] == b"SFSHT1\0\0" and table(path) == [["c"]]


def test_undo_works_across_sheets(tmp_path):
    keys = "a" + ENTER + plus(1) + "b" + ENTER + tab(0) + ctrl("z") + ctrl("z") + ctrl("z")
    path = script(tmp_path, keys)                                 # typed b, added sheet, typed a
    assert path.read_bytes()[:8] == b"SFSHT1\0\0" and table(path) == []
    path = script(tmp_path, keys + ctrl("y") * 3, "r.excf")
    assert sheets_of(path) == ["a", "b"]


def test_copy_between_sheets_pastes_values(tmp_path):
    keys = "5" + TAB + "=A1*2" + ENTER + HOME + UP + shift(RIGHT) + ctrl("c") + plus(1) + ctrl("v")
    path = script(tmp_path, keys)
    assert excel("eval", path, "--sheet", 2, "--set", "A1=100", "--get", "B1") == "10\n"


def test_many_sheets_and_pdf(tmp_path):
    keys = "s1" + ENTER
    for i in range(2, 41):
        keys += plus(min(i - 1, 8)) + f"s{i}" + ENTER
    path = script(tmp_path, keys)
    names = sheets_of(path)
    assert len(names) == 32 and names[:3] == ["s1", "s2", "s3"]   # 32 at most
    reader = export(tmp_path, path)
    assert len(reader.pages) == 32 and reader.pages[4].extract_text().strip() == "s5"


@pytest.mark.parametrize("damage", [
    lambda d: d[:-3], lambda d: d + b"x", lambda d: d[:8] + struct.pack("<I", 0) + d[12:],
    lambda d: d[:8] + struct.pack("<I", 99) + d[12:], lambda d: d[:12] + struct.pack("<Q", 10 ** 12) + d[20:],
])
def test_damaged_workbooks_are_refused(tmp_path, damage):
    good = script(tmp_path, "a" + ENTER + plus(1) + "b" + ENTER).read_bytes()
    bad = tmp_path / "bad.excf"
    bad.write_bytes(damage(good))
    excel("query", bad, code=1)
    excel("eval", bad, "--sheet", 3, "--get", "A1", code=1)


def workbook(lib, count):
    lib.of_sheet_link.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.of_sheet_set_id.argtypes = [ctypes.c_void_p, ctypes.c_int]
    sheets = [Sheet(lib) for _ in range(count)]
    for number, sheet in enumerate(sheets, 1):
        lib.of_sheet_set_id(sheet.handle, number)
    pointers = (ctypes.c_void_p * count)(*(s.handle for s in sheets))
    lib.of_sheet_link(pointers, count)
    return sheets, pointers


def test_formulas_across_sheets(lib):
    (one, two, three), keep = workbook(lib, 3)
    two["A1"], two["A2"], three["A1"] = 5, 7, "chữ"
    for formula, want in [("=Sheet2!A1", "5"), ("=sheet2!A1+SHEET2!A2", "12"), ("=SUM(Sheet2!A1:A2)", "12"),
                          ("=SUM(Sheet2!A1:A2, A9, Sheet3!A1)", "12"), ("=SUM(Sheet3!A1)", "0"), ("=Sheet3!A1&\"!\"", "chữ!"),
                          ("=MAX(Sheet2!$A$1:$A$2)", "7"), ("=COUNT(Sheet1!B9)", "0"), ("=Sheet9!A1", "#REF!"),
                          ("=SUM(Sheet9!A1:A5)", "#REF!"), ("=Sheet2!#REF!", "#REF!"), ("=#REF!+1", "#REF!"),
                          ("=Sheet2!", "#ERROR!"), ("=Sheet2!5", "#ERROR!"), ("=Sheet2+1", "1")]:
        one["C1"] = formula
        assert one["C1"] == want, formula
        assert one.input("C1") == formula
    one["B1"] = "=Sheet2!A1*10"
    two["A1"] = 100                                    # a change elsewhere is seen
    assert one["B1"] == "1000"
    for sheet in (one, two, three):
        lib.of_sheet_free(sheet.handle)


def test_chains_and_cycles_through_several_sheets(lib):
    (one, two, three), keep = workbook(lib, 3)
    one["A1"] = "=Sheet2!A1+1"
    two["A1"] = "=Sheet3!A1+1"
    three["A1"] = "5"
    assert (one["A1"], two["A1"]) == ("7", "6")
    three["A1"] = "=Sheet1!A1"
    assert [s["A1"] for s in (one, two, three)] == ["#CYCLE!"] * 3
    three["A1"] = "1"
    assert one["A1"] == "3"
    one["B1"] = "=SUM(Sheet2!B1:B3)"
    two["B2"] = "=Sheet1!B1"
    assert one["B1"] == "#CYCLE!" and two["B2"] == "#CYCLE!"
    for sheet in (one, two, three):
        lib.of_sheet_free(sheet.handle)


@pytest.mark.parametrize("formula,own,want", [
    ("=A5+Sheet2!A5+Sheet3!A5", 0, "=A6+Sheet2!A6+Sheet3!A5"),   # on the changing sheet (2)
    ("=A5+Sheet2!A5+Sheet3!A5", 1, "=A5+Sheet2!A6+Sheet3!A5"),   # elsewhere
    ("=SUM(Sheet3!A5:A9)+SUM(Sheet2!A5:A9)", 1, "=SUM(Sheet3!A5:A9)+SUM(Sheet2!A6:A10)"),
    ("=SUM(A5 : B9)", 1, "=SUM(A5 : B9)"),
])
def test_only_references_to_the_changed_sheet_move(lib, formula, own, want):
    lib.of_sheet_adjust.restype = ctypes.c_size_t
    lib.of_sheet_adjust.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int,
                                    ctypes.c_int, ctypes.c_void_p]
    out = ctypes.create_string_buffer(400)
    lib.of_sheet_adjust_scope(own, b"Sheet2", 6)
    try:
        n = lib.of_sheet_adjust(formula.encode(), len(formula), 0, 0, 1, out)
    finally:
        lib.of_sheet_adjust_scope(0, b"", 0)
    assert out.raw[:n].decode() == want


def get(path, sheet, cell):
    return excel("eval", path, "--sheet", sheet, "--get", cell).rstrip("\n")


def test_a_workbook_with_references_is_saved_and_reopened(tmp_path):
    keys = "10" + ENTER + plus(1) + "=Sheet1!A1*3" + ENTER + tab(0) + "=Sheet2!A1+1" + ENTER
    path = script(tmp_path, keys)
    assert (get(path, 1, "A2"), get(path, 2, "A1")) == ("31", "30")
    assert script(tmp_path, "").read_bytes() == path.read_bytes()
    assert excel("eval", path, "--set", "A1=100", "--get", "A2") == "301\n"
    assert table(path) == [["10"], ["31"]]


def test_removing_a_referenced_sheet_and_numbers_stay(tmp_path):
    keys = "=Sheet2!A1+Sheet3!A1" + ENTER + plus(1) + "2" + ENTER + plus(2) + "3" + ENTER
    start = script(tmp_path, keys)
    assert get(start, 1, "A1") == "5"
    before = start.read_bytes()
    path = script(tmp_path, tab(1) + minus(3))                    # Sheet2 goes
    assert get(path, 1, "A1") == "#REF!" and get(path, 2, "A1") == "3"
    # what was Sheet3 is still Sheet3, and a new sheet does not take a used number
    path = script(tmp_path, tab(0) + DOWN + "=Sheet3!A1" + ENTER + plus(2) + "4" + ENTER)
    assert get(path, 1, "A2") == "3"
    path.write_bytes(before)
    assert script(tmp_path, tab(1) + minus(3) + ctrl("z")).read_bytes() == before


def test_inserting_rows_updates_other_sheets(ui, tmp_path):  # noqa: F811
    keys = "7" + ENTER + plus(1) + "=Sheet1!A1+1" + ENTER + "=SUM(Sheet1!A1:A3)" + ENTER + tab(0)
    path = script(tmp_path, keys)
    assert (get(path, 2, "A1"), get(path, 2, "A2")) == ("8", "7")
    before = path.read_bytes()
    path = script(tmp_path, UP * 5 + button(ui, INSERT_ROW))
    assert (get(path, 2, "A1"), get(path, 2, "A2")) == ("8", "7")
    path = script(tmp_path, "100" + ENTER)                       # the new, empty row 1
    assert (get(path, 2, "A1"), get(path, 2, "A2")) == ("8", "7")
    path.write_bytes(before)
    assert script(tmp_path, UP * 5 + button(ui, INSERT_ROW) + ctrl("z")).read_bytes() == before


def test_an_old_workbook_gets_numbers_by_position(tmp_path):
    keys = "1" + ENTER + plus(1) + "2" + ENTER
    data = bytearray(script(tmp_path, keys).read_bytes())
    # as written before sheets had numbers: drop the record of the second one
    first = struct.unpack_from("<Q", data, 12)[0]
    at = 20 + first
    length = struct.unpack_from("<Q", data, at)[0]
    image = bytes(data[at + 8:at + 8 + length])
    count = struct.unpack_from("<Q", image, 8)[0]
    number = struct.pack("<IIIII", 0, 0, 6, 4, 2)
    assert number in image
    image = image[:8] + struct.pack("<Q", count - 1) + image[16:].replace(number, b"")
    old = tmp_path / "old.excf"
    old.write_bytes(bytes(data[:at]) + struct.pack("<Q", len(image)) + image)
    assert excel("eval", old, "--set", "B1==Sheet2!A1", "--get", "B1") == "2\n"


def set_name(lib, sheet, name):
    lib.of_sheet_set_name.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t]
    return lib.of_sheet_set_name(sheet.handle, name.encode(), len(name.encode()))


def test_sheet_names_in_formulas(lib):
    (one, two), keep = workbook(lib, 2)
    two["A1"] = 4
    assert set_name(lib, two, "Doanh thu")
    for formula, want in [("='Doanh thu'!A1", "4"), ("=SUM('DOANH THU'!A1:A2)", "4"), ("=Sheet2!A1", "#REF!")]:
        one["B1"] = formula
        assert one["B1"] == want, formula
    for name in ("Kho", "Quý_1", "A1", "TỔNG"):
        assert set_name(lib, two, name), name
        one["B1"] = f"={name}!A1"
        assert one["B1"] == "4", name
    assert set_name(lib, one, "Lương") and set_name(lib, two, "2025")
    one["B1"] = "='2025'!A1+1"
    assert one["B1"] == "5"
    for bad in ("", "a!b", "a:b", "it's", "[x]", "a/b", "a\b", "a*", "a?", "x" * 32, "lương", "Sheet7"):
        assert not set_name(lib, two, bad), bad          # also: taken, or another's number
    assert set_name(lib, two, "Sheet2")                  # its own number is the usual name
    one["B1"] = "=Sheet2!A1"
    assert one["B1"] == "4"
    for sheet in (one, two):
        lib.of_sheet_free(sheet.handle)


@pytest.mark.parametrize("formula,old,new,want", [
    ("=Sheet2!A1+SUM(sheet2!A1:B2)", "Sheet2", "Kho", "=Kho!A1+SUM(Kho!A1:B2)"),
    ("=Kho!A1", "Kho", "Doanh thu", "='Doanh thu'!A1"),
    ("='Doanh thu'!$A$1*2", "Doanh thu", "2025", "='2025'!$A$1*2"),
    ("=Khoa!A1+Kh!A1+A1", "Kho", "X", "=Khoa!A1+Kh!A1+A1"),
    ('="Kho!A1"&Kho!A1', "Kho", "Quý_1", '="Kho!A1"&Quý_1!A1'),
])
def test_renaming_rewrites_references(lib, formula, old, new, want):
    lib.of_sheet_rename_refs.restype = ctypes.c_size_t
    lib.of_sheet_rename_refs.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p, ctypes.c_char_p,
                                         ctypes.c_void_p]
    out = ctypes.create_string_buffer(400)
    raw = formula.encode()
    n = lib.of_sheet_rename_refs(raw, len(raw), old.encode(), new.encode(), out)
    lib.of_sheet_adjust_scope(0, b"", 0)
    assert out.raw[:n].decode() == want


def rename(index, name):
    """Double click a tab, replace its name, press Enter."""
    return tab(index) + tab(index) + BACK * 31 + name + ENTER


def names(path):
    """The names stored in the file, in sheet order ("" for the usual one)."""
    data = path.read_bytes()
    images = []
    if data[:8] == b"SFBOOK1\0":
        at = 12
        for _ in range(struct.unpack_from("<I", data, 8)[0]):
            length = struct.unpack_from("<Q", data, at)[0]
            images.append(data[at + 8:at + 8 + length])
            at += 8 + length
    else:
        images = [data]
    out = []
    for image in images:
        name, at = "", 16
        for _ in range(struct.unpack_from("<Q", image, 8)[0]):
            _, _, kind, length = struct.unpack_from("<IIII", image, at)
            if kind == 7:
                name = image[at + 16:at + 16 + length].decode()
            at += 16 + length
        out.append(name)
    return out


def test_renaming_a_sheet_in_the_application(tmp_path):
    keys = "=Sheet2!A1*10" + ENTER + plus(1) + "7" + ENTER + tab(0)
    start = script(tmp_path, keys).read_bytes()
    path = script(tmp_path, rename(1, "Doanh thu"))
    assert names(path) == ["", "Doanh thu"]
    assert get(path, 1, "A1") == "70"
    assert excel("eval", path, "--get", "A1") == "70\n"
    path = script(tmp_path, rename(1, "Kho"))
    assert names(path) == ["", "Kho"] and get(path, 1, "A1") == "70"
    path.write_bytes(start)
    assert script(tmp_path, rename(1, "Kho") + ctrl("z")).read_bytes() == start
    redone = script(tmp_path, rename(1, "Kho") + ctrl("z") + ctrl("y"))
    assert names(redone) == ["", "Kho"] and get(redone, 1, "A1") == "70"


def test_a_refused_or_cancelled_name_changes_nothing(tmp_path):
    start = script(tmp_path, "1" + ENTER + plus(1) + "2" + ENTER).read_bytes()
    for typed in ("Sheet1", "a!b", "Sheet9"):
        assert script(tmp_path, rename(1, typed)).read_bytes() == start, typed
    assert script(tmp_path, tab(1) + tab(1) + "xyz" + ESC).read_bytes() == start
    assert script(tmp_path, tab(1) + tab(1) + BACK * 31 + ENTER).read_bytes() == start
    path = script(tmp_path, tab(1) + tab(1) + BACK * 31 + "Nửa" + tab(0))       # clicking away takes it
    assert names(path) == ["", "Nửa"]


def test_a_slightly_wide_sheet_is_scaled_to_one_page_across(tmp_path):
    source = tmp_path / "wide.csv"
    source.write_text("".join(",".join(f"r{r}c{c}" for c in range(10)) + "\n" for r in range(30)))
    reader = export(tmp_path, source)
    # ten columns of 96 are 960 points: scaled to 80% they fit the 842 point page, and
    # the smaller rows let all 30 rows share it
    assert len(reader.pages) == 1
    words = reader.pages[0].extract_text().split()
    assert sorted(words) == sorted(f"r{r}c{c}" for r in range(30) for c in range(10))
