import os
import subprocess

import pytest

from conftest import OUT
from test_window import needs_display

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
LEFT, RIGHT, UP, DOWN, HOME, END, DEL = (chr(i) for i in range(1, 8))
BACK, ENTER, IME = "\x08", "\n", "\x10"


def run(tmp_path, keys, initial=None, name="doc.txt"):
    doc = tmp_path / name
    if initial is not None:
        doc.write_bytes(initial)
    script = tmp_path / "keys.bin"
    script.write_bytes(keys.encode())
    p = subprocess.run([EXE, "--script", str(script), str(doc)], cwd=tmp_path, timeout=30)
    assert not list(tmp_path.glob("crash-*.log"))
    return p.returncode, (doc.read_bytes() if doc.exists() else None)


def text(tmp_path, keys, initial=None):
    code, data = run(tmp_path, keys, initial)
    assert code == 0
    return data.decode()


def test_type_and_save_new_file(tmp_path):
    assert text(tmp_path, "Hello" + ENTER + "world") == "Hello\nworld"


def test_telex_and_vni(tmp_path):
    assert text(tmp_path, IME + "Tieengs Vieetj, dduwowcj!") == "Tiếng Việt, được!"
    (tmp_path / "doc.txt").unlink()
    assert text(tmp_path, IME + IME + "Tie6ng1 Vie6t5 2024") == "Tiếng Việt 2024"
    (tmp_path / "doc.txt").unlink()
    assert text(tmp_path, IME * 3 + "aas") == "aas"


def test_editing_keys(tmp_path):
    assert text(tmp_path, "abc" + LEFT + LEFT + "X") == "aXbc"
    assert text(tmp_path, HOME + DEL + END + "!", b"abc") == "bc!"
    assert text(tmp_path, END + BACK + BACK, "xệ✓".encode()) == "x"
    assert text(tmp_path, RIGHT + RIGHT + BACK, "đ✓z".encode()) == "đz"
    assert text(tmp_path, BACK + LEFT + UP + "a", b"") == "a"
    assert text(tmp_path, DEL + END + RIGHT + DOWN + "!", b"q") == "!"


def test_cursor_and_delete_keep_clusters_whole(tmp_path):
    nfd = "e\u0302\u0301"                       # one visible letter, three code points
    flag, family = "\U0001F1FB\U0001F1F3", "\U0001F468\u200d\U0001F469\u200d\U0001F467"
    doc = ("a" + nfd + flag + family).encode()
    assert text(tmp_path, END + BACK, doc) == "a" + nfd + flag
    assert text(tmp_path, END + BACK + BACK, doc) == "a" + nfd
    assert text(tmp_path, RIGHT + DEL, doc) == "a" + flag + family
    assert text(tmp_path, RIGHT + RIGHT + "|", doc) == "a" + nfd + "|" + flag + family
    assert text(tmp_path, END + LEFT + LEFT + LEFT + "|", doc) == "a|" + nfd + flag + family


def test_lines_break_by_unicode_rules(tmp_path):
    def second_line_start(content):
        out = text(tmp_path, DOWN + HOME + "|", content.encode())
        return out.index("|")

    # after a hyphen inside a long compound, which has no space to break at
    compound = "abcdefgh-" * 20
    at = second_line_start(compound)
    assert at % 9 == 0 and 0 < at < len(compound)
    # punctuation never starts a line
    for filler in range(1, 12):
        sentence = "a" * filler + " " + "từ, " * 60
        at = second_line_start(sentence)
        assert sentence[at] not in ",.", (filler, sentence[at - 5:at + 5])


def test_up_and_down_keep_the_column(tmp_path):
    assert text(tmp_path, END + DOWN + "X", b"mmmm\nmmmmmmmm\nmm") == "mmmm\nmmmmXmmmm\nmm"
    assert text(tmp_path, DOWN + DOWN + END + UP + UP + "Y", b"iiii\nii\niiiiii") == "iiYii\nii\niiiiii"


def test_wrapped_lines(tmp_path):
    long = b"word " * 80                      # wraps at 640 px
    out = text(tmp_path, DOWN + HOME + "|", long)
    at = out.index("|")
    assert 0 < at < len(long) and at % 5 == 0   # breaks after a space
    out = text(tmp_path, END + "|", long)
    assert out.index("|") == at - 1


def test_crlf_and_utf8_are_preserved(tmp_path):
    original = "dòng một\r\ndòng hai\r\n".encode()
    assert run(tmp_path, "", original) == (0, original)
    assert run(tmp_path, END + ENTER + "mới", original) == (0, "dòng một\r\nmới\r\ndòng hai\r\n".encode())


def test_non_utf8_file_is_never_overwritten(tmp_path):
    data = b"caf\xe9 latin-1\n"
    code, after = run(tmp_path, "x", data)
    assert code != 0 and after == data
    assert not list(tmp_path.glob("*.tmp"))


def test_unicode_file_name(tmp_path):
    code, data = run(tmp_path, "ok", name="tài liệu số 1.txt")
    assert (code, data) == (0, b"ok")


def test_large_document(tmp_path):
    original = ("Đây là một đoạn văn bản khá dài. " * 40 + "\n").encode() * 50
    out = text(tmp_path, DOWN * 30 + "Z", original)
    assert out.replace("Z", "", 1).encode() == original


@needs_display
def test_real_keyboard_path(tmp_path):
    doc = tmp_path / "typed.txt"
    p = subprocess.run([EXE, "--keytest", str(doc)], cwd=tmp_path, timeout=30)
    assert p.returncode == 0
    assert doc.read_text(encoding="utf-8") == "tiếng Việt\nx"


def ctrl(c):
    return "\x1b" + c


def shift(motion):
    return "\x1c" + motion


RIBBON = 80


def click(x, y):
    """y is measured from the top of the area below the ribbon."""
    return "\x1d" + chr(x // 8) + chr((y + RIBBON) // 4)


def drag(x, y):
    return "\x1e" + chr(x // 8) + chr((y + RIBBON) // 4)


def test_undo_redo_by_words(tmp_path):
    assert text(tmp_path, "one two three" + ctrl("z"), b"") == "one two "
    assert text(tmp_path, "one two three" + ctrl("z") * 2, b"") == "one "
    assert text(tmp_path, "one two" + ctrl("z") * 9 + ctrl("y") * 9, b"") == "one two"
    assert text(tmp_path, "abc" + BACK + BACK + ctrl("z"), b"") == "abc"
    assert text(tmp_path, "abc" + ctrl("z") + "d" + ctrl("y"), b"") == "d"
    assert text(tmp_path, IME + "Vieetj Nam" + ctrl("z"), b"") == "Việt "


def test_selection_with_shift(tmp_path):
    assert text(tmp_path, shift(RIGHT) * 3 + "X", b"abcdef") == "Xdef"
    assert text(tmp_path, END + shift(LEFT) * 2 + BACK, b"abcdef") == "abcd"
    assert text(tmp_path, shift(END) + DEL, b"abc\ndef") == "\ndef"
    assert text(tmp_path, shift(DOWN) + DEL, b"abc\ndef") == "def"
    assert text(tmp_path, ctrl("a") + "new", b"old\ntext") == "new"
    assert text(tmp_path, ctrl("a") + "new" + ctrl("z") * 2, b"old\ntext") == "old\ntext"
    # a plain motion drops the selection
    assert text(tmp_path, shift(RIGHT) + RIGHT + "X", b"abc") == "abXc"


def test_mouse_click_and_drag(tmp_path):
    doc = b"first line\nsecond line\nthird"
    assert text(tmp_path, click(0, 0) + "|", doc) == "|first line\nsecond line\nthird"
    assert text(tmp_path, click(500, 47) + "|", doc) == "first line\nsecond line|\nthird"
    assert text(tmp_path, click(500, 400) + "!", doc) == "first line\nsecond line\nthird!"
    assert text(tmp_path, click(0, 48) + drag(0, 72) + "X", doc) == "first line\nXthird"


ESC, TAB = "\x1f", "\t"


def test_find_selects_matches_in_turn(tmp_path):
    doc = b"one two three two"
    assert text(tmp_path, ctrl("f") + "two" + ENTER + ESC + "X", doc) == "one X three two"
    assert text(tmp_path, ctrl("f") + "two" + ENTER * 2 + ESC + "X", doc) == "one two three X"
    assert text(tmp_path, ctrl("f") + "two" + ENTER * 3 + ESC + "X", doc) == "one X three two"
    assert text(tmp_path, ctrl("f") + "zzz" + ENTER + ESC + "X", doc) == "Xone two three two"
    assert text(tmp_path, ctrl("f") + "twx" + BACK + "o" + ENTER + ESC + "X", doc) == "one X three two"


def test_find_ignores_case_and_accepts_vietnamese_input(tmp_path):
    doc = "chào VIỆT Nam".encode()
    assert text(tmp_path, IME + ctrl("f") + "vieetj" + ENTER + ESC + DEL, doc) == "chào  Nam"


def test_replace_one_and_all(tmp_path):
    doc = b"aXaXa"
    replace = ctrl("h") + "a" + TAB + "bb"
    assert text(tmp_path, replace + ENTER + ENTER, doc) == "bbXaXa"
    assert text(tmp_path, replace + ctrl("a"), doc) == "bbXbbXbb"
    assert text(tmp_path, replace + ctrl("a") + ESC + ctrl("z"), doc) == "aXaXa"
    # a replacement containing the search text does not loop
    assert text(tmp_path, ctrl("h") + "a" + TAB + "aa" + ctrl("a"), doc) == "aaXaaXaa"
    assert text(tmp_path, ctrl("h") + "X" + TAB + ctrl("a"), doc) == "aaa"
    assert text(tmp_path, ctrl("h") + TAB + "q" + ctrl("a"), doc) == "aXaXa"


@needs_display
def test_unopenable_file_shows_a_window_and_is_untouched(tmp_path):
    bad = tmp_path / "latin1.txt"
    bad.write_bytes(b"caf\xe9\n")
    app = subprocess.Popen([EXE, str(bad)], cwd=tmp_path)
    try:
        with pytest.raises(subprocess.TimeoutExpired):
            app.wait(timeout=1.5)
    finally:
        app.kill()
        app.wait()
    assert bad.read_bytes() == b"caf\xe9\n"
    assert not list(tmp_path.glob("crash-*.log"))


# ---- MVP matrix, stage 2 (see docs/MVP_TESTS.md) ----------------------------

def test_t2_1_piece_table_stress_50000_operations(lib):
    """The flat piece table; the B-tree itself does not exist yet."""
    import ctypes
    import random

    p, n = ctypes.c_void_p, ctypes.c_size_t
    lib.of_pt_new.restype, lib.of_pt_new.argtypes = p, [p, n]
    lib.of_pt_free.argtypes = [p]
    lib.of_pt_insert.argtypes = [p, n, ctypes.c_char_p, n, ctypes.c_uint32]
    lib.of_pt_delete.argtypes = [p, n, n]
    for name in ("of_pt_length", "of_pt_newlines"):
        getattr(lib, name).restype, getattr(lib, name).argtypes = n, [p]
    lib.of_pt_read.restype, lib.of_pt_read.argtypes = n, [p, n, p, n]
    rng = random.Random(21)
    table, model = lib.of_pt_new(None, 0), bytearray()
    for step in range(50_000):
        pos = rng.randrange(len(model) + 1)
        if model and (rng.random() < 0.45 or len(model) > 4000):
            count = rng.randrange(0, min(12, len(model) - pos) + 1)
            assert lib.of_pt_delete(table, pos, count)
            del model[pos:pos + count]
        else:
            piece = rng.choice([b"a", b"bc", b"\n", "ệ".encode(), b"xyz\nq"])
            assert lib.of_pt_insert(table, pos, piece, len(piece), rng.randrange(2))
            model[pos:pos] = piece
        assert lib.of_pt_length(table) == len(model)
        if step % 500 == 0 or step == 49_999:
            out = ctypes.create_string_buffer(len(model) + 1)
            assert lib.of_pt_read(table, 0, out, len(model)) == len(model)
            assert out.raw[:len(model)] == bytes(model)
            assert lib.of_pt_newlines(table) == model.count(b"\n")
    lib.of_pt_free(table)


@pytest.mark.skip(reason="T2.1 B-tree and T2.2 copy-on-write/epoch reclamation are not implemented")
def test_t2_2_snapshots_while_editing():
    pass


def test_t2_3_backspace_undo_redo_on_vietnamese(tmp_path):
    word = "Việt"
    assert text(tmp_path, word + BACK, b"") == "Việ"
    assert text(tmp_path, word + BACK + "\x1bz", b"") == word
    assert text(tmp_path, word + BACK + "\x1bz\x1by", b"") == "Việ"
    # a decomposed letter goes as a whole
    assert text(tmp_path, END + BACK, "Vie\u0302\u0323".encode()) == "Vi"


def hundred_pages(path):
    import struct

    body = "".join(f"Đoạn {i}: tiếng Việt có dấu, chữ đậm và nghiêng trong một dòng dài vừa phải.\n"
                   for i in range(4600)) + "KẾT"
    raw = body.encode()
    half = len(body[:len(body) // 2].encode())
    path.write_bytes(b"SFDOC1\0\0" + struct.pack("<Q", len(raw)) + raw + struct.pack("<I", 2)
                     + struct.pack("<IIII", half, 1, len(raw) - half, 2 | (3 << 6)))
    return body


def test_t2_4_hundred_pages_open_and_save_quickly(tmp_path):
    import time

    source = tmp_path / "long.adoc"
    body = hundred_pages(source)
    best = 10.0
    for round_ in range(5):                    # the best of five: CI is noisy
        old, new = ("KẾT", "HẾT") if round_ % 2 == 0 else ("HẾT", "KẾT")
        start = time.perf_counter()
        p = subprocess.run([EXE, "edit", str(source), old, new], cwd=tmp_path, timeout=30)
        best = min(best, time.perf_counter() - start)
        assert p.returncode == 0
    assert best < 0.1, f"open + save took {best * 1000:.0f} ms"
    out = subprocess.run([EXE, "read", str(source)], cwd=tmp_path, capture_output=True, timeout=30)
    assert out.stdout.decode() == body.replace("KẾT", "HẾT")


def test_t2_4_read_as_markdown(tmp_path):
    from test_format import build

    runs = [("Tiêu đề\n", 2 << 3), ("Mục nhỏ\n", 1 << 3), ("\n", 0),
            ("Chữ ", 0), ("đậm ", 1), ("và ", 0), ("nghiêng", 2), (", ", 0), ("cả hai", 3), (".\n", 0),
            ("táo\ncam\n", 1 << 11), ("một\nhai\n", 2 << 11),
            ("# không phải tiêu đề * [x] <b>_\n", 0), ("cuối", 4 | (1 << 8))]
    source = tmp_path / "m.adoc"
    source.write_bytes(build("".join(t for t, _ in runs), runs))
    p = subprocess.run([EXE, "read", str(source), "--markdown"], cwd=tmp_path, capture_output=True, timeout=30)
    assert p.returncode == 0
    assert p.stdout.decode() == (
        "# Tiêu đề\n\n## Mục nhỏ\n\nChữ **đậm** và *nghiêng*, ***cả hai***.\n\n"
        "- táo\n- cam\n\n1. một\n2. hai\n\n\\# không phải tiêu đề \\* \\[x\\] \\<b\\>\\_\n\ncuối\n")


def test_t2_4_markdown_of_an_empty_document(tmp_path):
    source = tmp_path / "e.txt"
    source.write_bytes(b"\n\n")
    p = subprocess.run([EXE, "read", str(source), "--markdown"], cwd=tmp_path, capture_output=True, timeout=30)
    assert (p.returncode, p.stdout) == (0, b"")


def test_t2_5_export_with_dash_o(tmp_path):
    pypdf = pytest.importorskip("pypdf")
    source = tmp_path / "s.txt"
    source.write_text("Tiếng Việt có dấu: đường, nghiêng, ỹ.", encoding="utf-8")
    p = subprocess.run([EXE, "export", str(source), "-o", str(tmp_path / "out.pdf")], cwd=tmp_path, timeout=30)
    assert p.returncode == 0
    reader = pypdf.PdfReader(str(tmp_path / "out.pdf"), strict=True)
    assert reader.pages[0].extract_text().strip() == "Tiếng Việt có dấu: đường, nghiêng, ỹ."


def test_t2_5_font_is_subset(tmp_path):
    """Only the glyphs used keep an outline, and those are unchanged."""
    import io

    pypdf = pytest.importorskip("pypdf")
    pytest.importorskip("fontTools")
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    from fontTools.ttLib import TTFont

    from conftest import ROOT

    sentence = "Đường đi khó: ắằẳẵặ ỨỪỬỮỰ, Ωμέγα."
    source = tmp_path / "s.txt"
    source.write_text(sentence, encoding="utf-8")
    assert subprocess.run([EXE, "export", str(source), str(tmp_path / "s.pdf")], timeout=30).returncode == 0
    assert (tmp_path / "s.pdf").stat().st_size < 120_000
    reader = pypdf.PdfReader(str(tmp_path / "s.pdf"), strict=True)
    font = reader.pages[0]["/Resources"]["/Font"]["/F0"]
    assert font["/BaseFont"].startswith("/SEMFIC+")
    descriptor = font["/DescendantFonts"][0]["/FontDescriptor"]
    data = descriptor["/FontFile2"].get_data()
    subset = TTFont(io.BytesIO(data), checkChecksums=2)         # 2: raise on mismatch
    original = TTFont(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"))
    assert subset["maxp"].numGlyphs == original["maxp"].numGlyphs
    cmap = original.getBestCmap()
    order = original.getGlyphOrder()
    used = {order.index(cmap[ord(c)]) for c in sentence}

    def outline(font_, gid):
        glyphs = font_.getGlyphSet()
        pen = DecomposingRecordingPen(glyphs)
        glyphs[font_.getGlyphOrder()[gid]].draw(pen)
        return pen.value

    for gid in used:
        assert outline(subset, gid) == outline(original, gid), order[gid]
    emptied = sum(1 for gid in range(subset["maxp"].numGlyphs)
                  if subset["loca"][gid] == subset["loca"][gid + 1])
    assert emptied > subset["maxp"].numGlyphs - 100
