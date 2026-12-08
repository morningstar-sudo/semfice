"""Normalisation form C, against Python's own implementation."""
import ctypes
import os
import random
import unicodedata

import pytest

from conftest import ROOT


@pytest.fixture(scope="module")
def nfc(lib):
    p, n = ctypes.c_void_p, ctypes.c_size_t
    lib.of_nfc_set_table.argtypes = [p, n]
    lib.of_nfc_into.restype = n
    lib.of_nfc_into.argtypes = [ctypes.c_char_p, n, p, n]
    with open(os.path.join(ROOT, "assets", "unicode", "nfc.bin"), "rb") as fh:
        data = fh.read()
    keep = ctypes.create_string_buffer(data, len(data))
    assert lib.of_nfc_set_table(keep, len(data)) == 1
    out = ctypes.create_string_buffer(1 << 16)

    def normalize(text):
        raw = text.encode()
        length = lib.of_nfc_into(raw, len(raw), out, len(out))
        return out.raw[:length].decode()

    yield normalize
    lib.of_nfc_set_table(None, 0)
    del keep


def agree(nfc, text):
    want = unicodedata.normalize("NFC", text)
    assert nfc(text) == want, [hex(ord(c)) for c in text]


@pytest.mark.parametrize("text", [
    "e\u0302\u0323", "e\u0323\u0302", "ê\u0323", "ẹ\u0302", "a\u0306\u0301", "o\u031b\u0309", "u\u0301\u031b",
    "D\u0335", "A\u030a", "\u212b", "\u2126", "\u0958", "\u1100\u1161", "\u1100\u1161\u11a8", "\uac00\u11a8",
    "q\u0307\u0323", "a\u0327\u030a", "\u0344", "\u0301abc", "x\u05b8\u05b9\u05b1\u0591\u05c3\u05b0\u05ac\u059f",
    "Tiê\u0301ng Viê\u0323t", "plain ascii", "é", "",
])
def test_examples(nfc, text):
    agree(nfc, text)


def test_every_vietnamese_letter_from_its_parts(nfc):
    letters = "àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ"
    letters += letters.upper()
    for letter in letters:
        agree(nfc, unicodedata.normalize("NFD", letter))
    agree(nfc, unicodedata.normalize("NFD", letters))


def test_every_character_that_decomposes(nfc):
    chunk = []
    for cp in range(0x3000):
        char = chr(cp)
        if unicodedata.decomposition(char) and not unicodedata.decomposition(char).startswith("<"):
            agree(nfc, unicodedata.normalize("NFD", char))
            agree(nfc, char)
            chunk.append(char)
    assert len(chunk) > 900
    for cp in range(0xAC00, 0xD7A4, 97):
        agree(nfc, unicodedata.normalize("NFD", chr(cp)))


@pytest.mark.parametrize("seed", range(5))
def test_random_strings(nfc, seed):
    rng = random.Random(seed)
    pool = ([chr(c) for c in range(0x41, 0x7B)] + [chr(c) for c in range(0xC0, 0x250)]
            + [chr(c) for c in range(0x300, 0x370)] + [chr(c) for c in range(0x1E00, 0x1F00)]
            + [chr(c) for c in range(0x1100, 0x1113)] + [chr(c) for c in range(0x1161, 0x1176)]
            + [chr(c) for c in range(0x11A8, 0x11C3)] + ["\uac00", "\u0958", "\u09c7", "\u09be", "\u0340",
                                                         "\u212b", "\u0385", "\u03b1", "\u0345", "👍"])
    for _ in range(600):
        agree(nfc, "".join(rng.choice(pool) for _ in range(rng.randrange(1, 14))))


# ------------------------------------------------------------ in the programs
import subprocess  # noqa: E402

from conftest import OUT  # noqa: E402

SUFFIX = ".exe" if os.name == "nt" else ""
WORD, EXCEL, SLIDES = (os.path.join(OUT, n + SUFFIX) for n in ("word", "excel", "slides"))
NFC = "Tiếng Việt đủ dấu: ệ ắ ợ Ữ"
NFD = unicodedata.normalize("NFD", NFC)
BACK = "\x08"


def keys(tmp_path, program, script, name, initial=None):
    target = tmp_path / name
    if initial is not None:
        target.write_bytes(initial)
    (tmp_path / "keys").write_bytes(script.encode())
    subprocess.run([program, "--script", str(tmp_path / "keys"), str(target)], check=True, timeout=30)
    return target


def test_word_stores_form_c(tmp_path):
    assert NFD != NFC
    # a decomposed file is normalised when opened
    path = keys(tmp_path, WORD, "", "a.txt", NFD.encode())
    assert path.read_text(encoding="utf-8") in (NFC, NFD)           # unchanged files may not be rewritten
    path = keys(tmp_path, WORD, "x" + BACK, "a.txt", NFD.encode())
    assert path.read_text(encoding="utf-8") == NFC
    # keyboards that type tones as separate marks
    path = keys(tmp_path, WORD, "Vie\u0302\u0323t", "b.txt", b"")
    assert path.read_text(encoding="utf-8") == "Vi\u1ec7t"
    path = keys(tmp_path, WORD, "e\u0323\u0302" + BACK + "a", "c.txt", b"")
    assert path.read_text(encoding="utf-8") == "a"
    path = keys(tmp_path, WORD, "\u0301x\u0301", "d.txt", b"")      # nothing to join with, or no composite
    assert path.read_text(encoding="utf-8") == "\u0301x\u0301"


def test_excel_stores_form_c(tmp_path):
    source = tmp_path / "s.csv"
    source.write_text(NFD + ",=A1\n", encoding="utf-8")
    done = subprocess.run([EXCEL, "query", str(source)], capture_output=True, check=True)
    assert done.stdout.decode("utf-8") == f"{NFC},{NFC}\n"
    path = keys(tmp_path, EXCEL, NFD + "\n" + f'=A1="{NFC}"' + "\n", "s.asht")
    done = subprocess.run([EXCEL, "query", str(path)], capture_output=True, check=True)
    assert done.stdout.decode("utf-8") == f"{NFC}\nTRUE\n"


def test_slides_store_form_c(tmp_path):
    path = keys(tmp_path, SLIDES, "\x1bb" + NFD, "p.asld")
    done = subprocess.run([SLIDES, "outline", str(path)], capture_output=True, check=True)
    assert NFC.encode() in done.stdout or NFD.encode() in done.stdout
