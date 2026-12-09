"""Speaker notes of a slide: the area below it, and the NOTE block of the .pptf file."""
import struct
import subprocess

import pytest

from test_slides import EXE, ENTER, ESC, TEXT, build, ctrl, edit, rendered

AREA = "\x1d" + chr(400 // 8) + chr(576 // 8)          # a press in the notes area of the 960 x 640 window
BACK = "\x08"


def notes_of(data):
    """The notes of every slide, from the end of an .pptf, or None without a NOTE block."""
    at = data.rfind(b"NOTE")
    if at < 0:
        return None
    total = struct.unpack_from("<I", data, at + 4)[0]
    assert at + 8 + total == len(data)
    out, p = [], at + 8
    while p < len(data):
        n = struct.unpack_from("<I", data, p)[0]
        out.append(data[p + 4:p + 4 + n].decode())
        p += 4 + n
    return out


def run(tmp_path, keys, deck):
    path = tmp_path / "n.pptf"
    path.write_bytes(deck)
    (tmp_path / "k").write_bytes(keys.encode())
    subprocess.run([EXE, "--script", str(tmp_path / "k"), str(path)], check=True, timeout=60)
    return path.read_bytes()


TWO = build([[dict(type=TEXT, x=60, y=40, w=500, h=90, colour=0, text="một")], []])


def test_typing_into_the_notes(tmp_path):
    got = notes_of(run(tmp_path, AREA + "Nói chậm" + ENTER + "dòng hai", TWO))
    assert got == ["Nói chậm\ndòng hai", ""]
    assert notes_of(run(tmp_path, AREA + "abc" + BACK + BACK + BACK + BACK, TWO)) is None     # all gone: no block
    assert notes_of(run(tmp_path, AREA + "xyz" + BACK, TWO)) == ["xy", ""]
    assert notes_of(run(tmp_path, AREA + "Việt" + BACK, TWO)) == ["Việ", ""]                   # a whole character
    # notes belong to the slide that is showing
    assert notes_of(run(tmp_path, "\x15" + AREA + "hai", TWO)) == ["", "hai"]


def test_escape_leaves_the_notes_and_typing_goes_back_to_the_slide(tmp_path):
    data = run(tmp_path, AREA + "ghi" + ESC + ctrl("b") + "hộp", TWO)
    assert notes_of(data) == ["ghi", ""]
    assert b"hp" not in data and "hộp".encode() in data


def test_undo_and_redo_cover_the_notes(tmp_path):
    assert notes_of(run(tmp_path, AREA + "a b c" + ctrl("z") * 9, TWO)) is None
    assert notes_of(run(tmp_path, AREA + "a b c" + ctrl("z") * 9 + ctrl("y") * 9, TWO)) == ["a b c", ""]


def test_duplicating_a_slide_copies_them(tmp_path):
    got = notes_of(run(tmp_path, AREA + "giữ lại" + ESC + ctrl("j"), TWO))
    assert got == ["giữ lại", "giữ lại", ""]


def test_the_limit(tmp_path):
    got = notes_of(run(tmp_path, AREA + "x" * 1100, TWO))
    assert len(got[0]) == 1000


def test_saved_notes_load_again_and_are_drawn(tmp_path):
    data = run(tmp_path, AREA + "Nhớ nói chậm", TWO)
    assert run(tmp_path, "", data) == data
    path = tmp_path / "s.pptf"
    path.write_bytes(data)
    out = subprocess.run([EXE, "outline", str(path)], capture_output=True, check=True).stdout.decode()
    assert "Notes: Nhớ nói chậm" in out
    # the picture of the window has text in the notes area, and the slide fits above it
    with_notes = tmp_path / "w1.bmp"
    without = tmp_path / "w2.bmp"
    plain = tmp_path / "p.pptf"
    plain.write_bytes(TWO)
    subprocess.run([EXE, "render", str(path), str(with_notes), "--window"], check=True, timeout=60)
    subprocess.run([EXE, "render", str(plain), str(without), "--window"], check=True, timeout=60)
    a, b = with_notes.read_bytes(), without.read_bytes()
    rows = lambda raw: [raw[54 + y * 800 * 4:54 + (y + 1) * 800 * 4] for y in range(600)]
    ra, rb = rows(a), rows(b)
    notes_rows = range(600 - 24 - 60, 600 - 24)
    assert any(ra[y] != rb[y] for y in notes_rows)
    assert all(ra[y] == rb[y] for y in range(80, 600 - 24 - 60))        # nothing above them changed


@pytest.mark.parametrize("damage", [
    lambda d: d[:-1],                                                    # cut
    lambda d: d + b"x",                                                  # junk after
    lambda d: d.replace(b"NOTE", b"NOTX"),
    lambda d: d[:d.rfind(b"NOTE") + 4] + struct.pack("<I", 7) + d[d.rfind(b"NOTE") + 8:],      # wrong length
])
def test_damaged_note_blocks_are_refused(tmp_path, damage):
    data = run(tmp_path, AREA + "abc", TWO)
    path = tmp_path / "bad.pptf"
    path.write_bytes(damage(data))
    assert subprocess.run([EXE, "outline", str(path)], capture_output=True).returncode != 0


def test_too_long_or_broken_text_in_notes_is_refused(tmp_path):
    base = build([[]])
    block = struct.pack("<I", 1001) + b"x" * 1001
    long_notes = base + b"NOTE" + struct.pack("<I", len(block)) + block
    broken = base + b"NOTE" + struct.pack("<II", 5, 1) + b"\xff"
    for data in (long_notes, broken):
        path = tmp_path / "bad.pptf"
        path.write_bytes(data)
        assert subprocess.run([EXE, "outline", str(path)], capture_output=True).returncode != 0


# --------------------------------------------------------------- find in the notes
def noted(slides, notes):
    block = b"".join(len(n.encode()).to_bytes(4, "little") + n.encode() for n in notes)
    return build(slides) + b"NOTE" + (len(block)).to_bytes(4, "little") + block


def test_find_and_replace_reach_the_speaker_notes(tmp_path):
    deck = noted([[dict(text="Budget")], [dict(text="Other")]], ["remember the plan", "no match"])
    # the words are only in the notes of slide 1: found there, and typing goes to the notes
    data = run(tmp_path, ctrl("f") + "plan" + ENTER + ESC + "!", deck)
    assert notes_of(data)[0] == "remember the plan!"
    # replace all: the notes change too, as one undo step
    keys = ctrl("h") + "plan" + "	" + "idea" + ctrl("a") + ESC
    assert notes_of(run(tmp_path, keys, deck)) == ["remember the idea", "no match"]
    assert notes_of(run(tmp_path, keys + ctrl("z"), deck)) == ["remember the plan", "no match"]
    # one by one: the first Enter finds, the second replaces in the notes
    keys = ctrl("h") + "plan" + "	" + "idea" + ENTER + ENTER + ESC
    assert notes_of(run(tmp_path, keys, deck))[0] == "remember the idea"
