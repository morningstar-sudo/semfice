"""Damaged files must be refused or read, never crash a program."""
import os
import random
import struct
import subprocess

import pytest

from conftest import OUT
from test_excel import ENTER, plus, tab
from test_format import build as adoc
from test_slides import build as asld
from test_slides import bmp, with_picture

SUFFIX = ".exe" if os.name == "nt" else ""
WORD, EXCEL, SLIDES = (os.path.join(OUT, n + SUFFIX) for n in ("word", "excel", "slides"))
# a longer or different run: SEMFICE_FUZZ_ROUNDS=5000 SEMFICE_FUZZ_SEED=7
ROUNDS = int(os.environ.get("SEMFICE_FUZZ_ROUNDS", "150"))
SEED = int(os.environ.get("SEMFICE_FUZZ_SEED", "0")) * 1000
INTERESTING = [0, 1, 2, 3, 7, 16, 31, 32, 33, 255, 256, 4095, 4096, 65535, 65536, 0x7FFFFFFF, 0x80000000,
               0xFFFFFFFF]


def damage(rng, data):
    data = bytearray(data)
    for _ in range(rng.randrange(1, 5)):
        kind = rng.randrange(7)
        at = rng.randrange(len(data) + 1)
        if kind == 0 and data:
            data[at % len(data)] ^= 1 << rng.randrange(8)
        elif kind == 1 and len(data) >= 4:                   # a length or count field
            data[at % (len(data) - 3):at % (len(data) - 3) + 4] = struct.pack("<I", rng.choice(INTERESTING))
        elif kind == 2:
            del data[at:at + rng.randrange(1, 40)]
        elif kind == 3:
            data[at:at] = rng.randbytes(rng.randrange(1, 12))
        elif kind == 4:
            data[at:at] = data[at:at + rng.randrange(1, 60)]  # repeat a piece
        elif kind == 5:
            del data[at:]
        else:
            data[at:at] = rng.choice([b"'", b'"', b"!", b"=", b":", b"(", b"\n", b"\xff", b"\xe1\xbb", b"#REF!",
                                      b"=" + b"(" * 300, b"=Sheet1!", b"'x'!A1", b"A" * 40 + b"1" * 20])
    return bytes(data)


def check(tmp_path, program, args, name, content):
    path = tmp_path / name
    path.write_bytes(content)
    try:
        done = subprocess.run([program, *args(str(path))], capture_output=True, timeout=30, cwd=tmp_path)
    except subprocess.TimeoutExpired:
        pytest.fail(f"hang: {content!r}")
    crashes = list(tmp_path.glob("crash-*.log"))
    assert done.returncode in (0, 1) and not crashes, (done.returncode, content.hex(), done.stderr[-300:])


def run_rounds(tmp_path, seed, program, args, name, samples):
    rng = random.Random(SEED + seed)
    for _ in range(ROUNDS):
        check(tmp_path, program, args, name, damage(rng, rng.choice(samples)))


def workbook(tmp_path):
    keys = ("12" + ENTER + "chữ" + ENTER + "=SUM(A1:A2)*2" + ENTER + plus(1) + "=Sheet1!A1+1" + ENTER
            + tab(1) + tab(1) + "\x08" * 31 + "Kho hàng" + ENTER + tab(0) + "='Kho hàng'!A1" + ENTER + "\x1bb")
    (tmp_path / "keys").write_bytes(keys.encode())
    path = tmp_path / "seed.asht"
    subprocess.run([EXCEL, "--script", str(tmp_path / "keys"), str(path)], check=True, timeout=30)
    return path.read_bytes()


def test_spreadsheets(tmp_path):
    book = workbook(tmp_path)
    assert book[:8] == b"SFBOOK1\0"
    first = book[20:20 + struct.unpack_from("<Q", book, 12)[0]]
    run_rounds(tmp_path, 1, EXCEL, lambda p: ["query", p], "f.asht", [book, first])


def test_csv_with_formulas(tmp_path):
    sample = ("a,b,c\n1,2,=A2+B2\n\"q\"\"uote\",=SUM(A1:C2),=IF(A2>1,\"x\",Sheet1!A1)\n"
              "='y'!A1,=#REF!,=ROUND(2^0.5,3)&\"%\"\n").encode()
    run_rounds(tmp_path, 2, EXCEL, lambda p: ["query", p], "f.csv", [sample])


def test_formula_soup(tmp_path):
    """Random strings of formula pieces."""
    pieces = ["=", "A1", "B2:C3", "SUM(", "VLOOKUP(", "XLOOKUP(", "CONCAT(", "COUNTA(", "AND(", "OR(", "A1:XFD99999", "1", ")", ",", "+", "-", "*", "/", "^", "&", "%", "<>", "<=", '"', "'", "!",
              ":", "$", "1.5", "e9", "Sheet1", "Sheet2!", "#REF!", "TRUE", " ", "ệ", "IF(", "ABS(", "(", "999999999"]
    rng = random.Random(SEED + 3)
    for _ in range(ROUNDS):
        lines = ["=" + "".join(rng.choice(pieces) for _ in range(rng.randrange(0, 40))) for _ in range(6)]
        body = "\n".join(",".join('"' + line.replace('"', '""') + '"' for line in lines[i:i + 3]) for i in (0, 3))
        check(tmp_path, EXCEL, lambda p: ["query", p], "s.csv", body.encode())


def test_documents(tmp_path):
    text = "Tiêu đề\nmột đoạn văn có định dạng\nmục một\nmục hai"
    sample = adoc(text, [(text[:8], 1 | (2 << 3)), (text[8:], (1 << 11) | (3 << 15) | (1 << 18))])
    samples = [sample, sample + b"PAGE" + struct.pack("<I", 3), adoc("", [])]
    run_rounds(tmp_path, 4, WORD, lambda p: ["read", p], "f.adoc", samples)


def test_documents_through_pdf_export(tmp_path):
    text = "xuất ra PDF\n" * 30
    run_rounds(tmp_path, 5, WORD, lambda p: ["export", p, str(tmp_path / "o.pdf")], "e.adoc",
               [adoc(text, [(text, 0)])])


def test_presentations_and_pictures(tmp_path):
    shapes = asld([[dict(text="chữ"), dict(type=4, w=100, h=0), dict(type=3, text="tròn")], []])
    picture = with_picture(bmp(9, 7, 24))
    deep = with_picture(bmp(5, 5, 32, True, True))
    run_rounds(tmp_path, 6, SLIDES, lambda p: ["render", p, str(tmp_path / "o.bmp")], "f.asld",
               [shapes, picture, deep])


# ---------------------------------------------------- random hands on the keyboard
TYPING = ["a", "b", " ", "1", "2", "=", "+", "(", ")", ":", "!", "'", '"', "A1", "SUM(", "Sheet1!", "đ", "ệ", "👍",
          "ee", "s", "f", "\n", "\t", ".", ",", "%", "-", "\u0301", "\u0323", "\u0302", "e\u0302", "\u1100", "\u1161"]


def hands(rng, length, width=640, height=480, step=4):
    """A key script: typing, motions, shortcuts, clicks and drags anywhere.
    Pointer bytes are x / 8 and y / `step`."""
    point = lambda: chr(rng.randrange(width // 8)) + chr(min(rng.randrange(height // step), 127))
    out = []
    for _ in range(length):
        roll = rng.random()
        if roll < 0.35:
            out.append(rng.choice(TYPING))
        elif roll < 0.50:
            out.append(chr(rng.randrange(1, 9)))                      # arrows, Home, End, Delete, Backspace
        elif roll < 0.58:
            out.append("\x1c" + chr(rng.randrange(1, 7)))             # with Shift
        elif roll < 0.61:
            out.append("\x13" + chr(rng.randrange(1, 9)))             # with Ctrl
        elif roll < 0.72:
            out.append("\x1b" + rng.choice("abcdefghijklmqrtuvxyz"))  # no file commands
        elif roll < 0.90:
            out.append("\x1d" + point() + "\x16")                     # click
        elif roll < 0.95:
            out.append("\x1d" + point() + "\x1e" + point() + "\x16")  # drag
        else:
            out.append(rng.choice(["\x10", "\x14", "\x15", "\x1f"]))
    return "".join(out)


def mash(tmp_path, program, extension, seed, rounds, **view):
    rng = random.Random(SEED + seed)
    keys = tmp_path / "keys"
    target = tmp_path / ("m" + extension)
    for number in range(rounds):
        if number % 8 == 0:
            target.unlink(missing_ok=True)                            # else build on the last one
        script = hands(rng, rng.randrange(20, 250), **view)
        keys.write_bytes(script.encode())
        try:
            done = subprocess.run([program, "--script", str(keys), str(target)], capture_output=True,
                                  timeout=60, cwd=tmp_path)
        except subprocess.TimeoutExpired:
            pytest.fail(f"hang in round {number}: {script!r}")
        crashes = list(tmp_path.glob("crash-*.log"))
        assert done.returncode in (0, 1) and not crashes, (number, done.returncode, script,
                                                           crashes[0].read_text() if crashes else done.stderr)


@pytest.mark.parametrize("program,extension,view", [
    (WORD, ".adoc", {}),                                      # each program's script view
    (EXCEL, ".asht", dict(width=960, height=640, step=8)),
    (SLIDES, ".asld", dict(width=960, height=640, step=8)),
], ids=["word", "excel", "slides"])
def test_random_hands(tmp_path, program, extension, view):
    mash(tmp_path, program, extension, 20, max(ROUNDS // 2, 1), **view)


def test_damaged_font_files(tmp_path):
    """The name and rights tables of installed fonts are read at start."""
    from conftest import ROOT
    with open(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"), "rb") as fh:
        font = fh.read()
    tables = {font[12 + 16 * i:16 + 16 * i]: struct.unpack_from(">II", font, 20 + 16 * i)
              for i in range(struct.unpack_from(">H", font, 4)[0])}
    folder = tmp_path / "fonts"
    folder.mkdir()
    rng = random.Random(SEED + 30)
    env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
    for number in range(ROUNDS):
        data = bytearray(font)
        for _ in range(rng.randrange(1, 12)):
            offset, length = tables[rng.choice([b"name", b"name", b"OS/2", b"cmap", b"head"])]
            at = offset + rng.randrange(min(length, 400) - 1)
            data[at:at + 2] = struct.pack(">H", rng.choice([0, 1, 2, 12, 255, 4096, 0x7FFF, 0xFFFF,
                                                             rng.randrange(65536)]))
        if rng.random() < 0.15:
            del data[rng.randrange(len(data)):]
        (folder / "f.ttf").write_bytes(data)
        done = subprocess.run([WORD, "fonts"], capture_output=True, env=env, timeout=30, cwd=tmp_path)
        assert done.returncode == 0 and not list(tmp_path.glob("crash-*.log")), (number, done.returncode)


def test_damaged_font_collections(tmp_path):
    from conftest import ROOT
    from fontTools.ttLib import TTCollection, TTFont
    bundle = TTCollection()
    bundle.fonts = [TTFont(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"))]
    bundle.save(tmp_path / "seed.bin")
    seed = (tmp_path / "seed.bin").read_bytes()
    folder = tmp_path / "fonts"
    folder.mkdir()
    env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
    rng = random.Random(SEED + 31)
    for number in range(ROUNDS):
        data = bytearray(seed)
        for _ in range(rng.randrange(1, 8)):
            at = rng.randrange(400 if rng.random() < 0.9 else len(data) - 4)
            data[at:at + 4] = struct.pack(">I", rng.choice(INTERESTING + [rng.randrange(1 << 32)]))
        if rng.random() < 0.1:
            del data[rng.randrange(len(data)):]
        (folder / "f.ttc").write_bytes(data)
        done = subprocess.run([WORD, "fonts"], capture_output=True, env=env, timeout=30, cwd=tmp_path)
        assert done.returncode == 0 and not list(tmp_path.glob("crash-*.log")), (number, done.returncode)
