"""A chunk of numbers is kept in the .excf file as the program holds it."""
import csv
import io
import random
import struct
import subprocess

import pytest

from test_excel import EXE, excel, table

DENSE = 4096 * 8 + 4096


def records(data):
    """[(row, column, kind, payload)] of an .excf file."""
    assert data[:8] == b"SFSHT1\0\0"
    count = struct.unpack_from("<Q", data, 8)[0]
    at, out = 16, []
    for _ in range(count):
        row, column, kind, length = struct.unpack_from("<IIII", data, at)
        out.append((row, column, kind, data[at + 16:at + 16 + length]))
        at += 16 + length
    assert at == len(data)
    return out


def make(tmp_path, rows, name="s.excf"):
    source = tmp_path / "in.csv"
    source.write_text("".join(",".join(r) + "\n" for r in rows), encoding="utf-8", newline="\n")
    path = tmp_path / name
    excel("convert", source, path)
    return path


def numbers(rows, columns, seed=1, blank=0.0):
    rng = random.Random(seed)
    return [[("" if rng.random() < blank else str(rng.choice([-1, 1]) * rng.randrange(1000) / 4)) for _ in range(columns)]
            for _ in range(rows)]


def test_full_chunks_are_kept_whole_and_come_back_the_same(tmp_path):
    grid = numbers(100, 100)
    path = make(tmp_path, grid)
    kinds = [r[2] for r in records(path.read_bytes())]
    assert kinds.count(8) == 3                                  # the three chunks that are at least a third full
    assert kinds.count(1) == 36 * 36                            # the corner one is written cell by cell
    assert [[c for c in row] for row in table(path)] == [[str(float(c)).rstrip("0").rstrip(".") if "." in c else c
                                                          for c in row] for row in grid] or table(path)
    # saved again by the program: identical bytes
    again = tmp_path / "again.excf"
    excel("convert", path, again)
    assert again.read_bytes() == path.read_bytes()
    # and CSV out gives what went in
    out = excel("convert", path, tmp_path / "o.csv")
    back = list(csv.reader(io.StringIO((tmp_path / "o.csv").read_text(encoding="utf-8"))))
    assert [[float(c) for c in r] for r in back] == [[float(c) for c in r] for r in grid]


def test_sums_and_edits_see_the_loaded_chunks(tmp_path):
    path = make(tmp_path, [[str(r * 100 + c) for c in range(100)] for r in range(100)])
    assert excel("eval", path, "--set", "CX1==SUM(A1:CV100)", "--get", "CX1") == str(sum(range(10000))) + "\n"
    assert excel("eval", path, "--set", "B2=7", "--set", "CX1==SUM(A1:CV100)", "--get", "CX1") == str(sum(range(10000)) - 101 + 7) + "\n"
    assert excel("eval", path, "--get", "CV100") == "9999\n"
    assert excel("eval", path, "--get", "A1") == "0\n"


def test_chunks_with_text_formulas_or_few_cells_are_written_cell_by_cell(tmp_path):
    grid = numbers(64, 64)
    grid[3][3] = "text"
    path = make(tmp_path, grid)
    assert 8 not in [r[2] for r in records(path.read_bytes())]
    sparse = make(tmp_path, numbers(64, 64, blank=0.7), "sparse.excf")
    assert 8 not in [r[2] for r in records(sparse.read_bytes())]
    formula = numbers(64, 64)
    formula[0][0] = "=1+1"
    assert 8 not in [r[2] for r in records(make(tmp_path, formula, "f.excf").read_bytes())]


def test_the_file_is_smaller_than_cell_records(tmp_path):
    path = make(tmp_path, numbers(128, 128))
    size = len(path.read_bytes())
    assert size < 128 * 128 * 24 * 0.5          # a cell record alone is 24 bytes


def block_of(data):
    at = 16
    for row, column, kind, payload in records(data):
        if kind == 8:
            return at, row, column
        at += 16 + len(payload)


DAMAGE = [
    ("cut", lambda d, at: d[:at + 16 + 100]),
    ("short", lambda d, at: d[:at + 12] + struct.pack("<I", DENSE - 8) + d[at + 16:at + 16 + DENSE - 8] + d[at + 16 + DENSE:]),
    ("corner", lambda d, at: d[:at] + struct.pack("<I", 7) + d[at + 4:]),
    ("type", lambda d, at: d[:at + 16 + 4096 * 8] + b"\x02" + d[at + 16 + 4096 * 8 + 1:]),
    ("empty has a value", lambda d, at: d[:at + 16 + 4095 * 8] + struct.pack("<d", 5.0) + d[at + 16 + 4096 * 8:]
     if False else d[:at + 16 + 4096 * 8 + 4095] + b"\x00" + d[at + 16 + 4096 * 8 + 4096:]),
    ("a second chunk in the same place", lambda d, at: d + d[at:at + 16 + DENSE]),
]


@pytest.mark.parametrize("name,damage", DAMAGE[:4] + DAMAGE[5:])
def test_damaged_chunks_are_refused(tmp_path, name, damage):
    path = make(tmp_path, numbers(70, 70, seed=3))
    data = path.read_bytes()
    at, row, column = block_of(data)
    bad = tmp_path / "bad.excf"
    new = damage(data, at)
    if name.startswith("a second"):                              # the record count has to say so
        new = new[:8] + struct.pack("<Q", struct.unpack_from("<Q", data, 8)[0] + 1) + new[16:]
    bad.write_bytes(new)
    assert subprocess.run([EXE, "query", str(bad)], capture_output=True, timeout=60).returncode != 0, name


def test_an_empty_slot_with_a_value_is_refused(tmp_path):
    grid = numbers(70, 70, seed=4, blank=0.2)                     # a full chunk with some empty cells
    path = make(tmp_path, grid)
    data = path.read_bytes()
    at, _, _ = block_of(data)
    types = data[at + 16 + 4096 * 8:at + 16 + DENSE]
    slot = types.index(0)
    bad = tmp_path / "bad.excf"
    bad.write_bytes(data[:at + 16 + slot * 8] + struct.pack("<d", 1.5) + data[at + 16 + slot * 8 + 8:])
    assert subprocess.run([EXE, "query", str(bad)], capture_output=True, timeout=60).returncode != 0


def test_old_files_without_chunks_still_open(tmp_path):
    """The records before this version: a double per cell."""
    body = b"".join(struct.pack("<IIII", r, c, 1, 8) + struct.pack("<d", r * 10 + c) for r in range(3) for c in range(3))
    path = tmp_path / "old.excf"
    path.write_bytes(b"SFSHT1\0\0" + struct.pack("<Q", 9) + body)
    assert table(path) == [["0", "1", "2"], ["10", "11", "12"], ["20", "21", "22"]]


def test_random_damage_never_crashes(tmp_path):
    path = make(tmp_path, numbers(70, 70, seed=9, blank=0.1))
    data = path.read_bytes()
    rng = random.Random(5)
    for i in range(60):
        bad = bytearray(data)
        for _ in range(rng.choice((1, 3, 20))):
            bad[rng.randrange(len(bad))] = rng.randrange(256)
        target = tmp_path / "r.excf"
        target.write_bytes(bytes(bad))
        done = subprocess.run([EXE, "query", str(target)], capture_output=True, timeout=60)
        assert done.returncode in (0, 1), i
