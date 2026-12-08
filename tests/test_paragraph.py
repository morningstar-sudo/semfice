"""Alignment, word-wise movement, paging, double click and the scrollbar."""
import pytest

from test_cli import cli
from test_format import build, doc, parse, pdf_of
from test_word import END, HOME, BACK, DEL, LEFT, RIGHT, ctrl, click, run, shift, text

CENTRE, RIGHTA, JUSTIFY = 1 << 6, 2 << 6, 3 << 6


def cm(motion):
    return "\x13" + motion


PGUP, PGDN = "\x14", "\x15"


def test_alignment_applies_to_whole_paragraphs(tmp_path):
    base = build("one\ntwo\nthree", [("one\ntwo\nthree", 0)])
    assert doc(tmp_path, ctrl("m"), base)[1] == [("one\n", CENTRE), ("two\nthree", 0)]
    assert doc(tmp_path, RIGHT * 5 + ctrl("r"), base)[1] == [("one\n", 0), ("two\n", RIGHTA), ("three", 0)]
    assert doc(tmp_path, ctrl("a") + ctrl("j"), base)[1] == [("one\ntwo\nthree", JUSTIFY)]
    assert doc(tmp_path, ctrl("m") + ctrl("l"), base)[1] == [("one\ntwo\nthree", 0)]
    assert doc(tmp_path, ctrl("m") + ctrl("z"), base)[1] == [("one\ntwo\nthree", 0)]


def test_new_text_takes_the_alignment(tmp_path):
    (tmp_path / "d.adoc").unlink(missing_ok=True)
    assert doc(tmp_path, ctrl("r") + "ab\ncd") == ("ab\ncd", [("ab\ncd", RIGHTA)])


@pytest.mark.parametrize("style,x,where", [
    (0, 600, 2), (0, 0, 0),
    (RIGHTA, 400, 0), (RIGHTA, 624, 2),
    (CENTRE, 100, 0), (CENTRE, 560, 2),
])
def test_clicks_follow_the_alignment(tmp_path, style, x, where):
    (tmp_path / "d.adoc").write_bytes(build("ab", [("ab", style)]))
    content, _ = doc(tmp_path, click(x, 24) + "|")
    assert content.index("|") == where


def test_justified_lines_reach_the_margin(tmp_path):
    words = "mot hai ba bon nam " * 20
    just, _ = doc(tmp_path, click(616, 24) + "|", build(words, [(words, JUSTIFY)]))
    # stretched to the margin, a click on it lands at the end of the
    # last word of the first line, which is followed by the trailing space
    at = just.index("|")
    assert words[at - 1] != " " and words[at] == " " and at > 50
    # the last line of a paragraph is not stretched
    short = "mot hai"
    out, _ = doc(tmp_path, click(400, 24) + "|", build(short, [(short, JUSTIFY)]))
    assert out == "mot hai|"


def test_word_movement_and_deletion(tmp_path):
    line = b"one two  three"
    assert text(tmp_path, cm(RIGHT) + "|", line) == "one |two  three"
    assert text(tmp_path, cm(RIGHT) * 2 + "|", line) == "one two  |three"
    assert text(tmp_path, END + cm(LEFT) + "|", line) == "one two  |three"
    assert text(tmp_path, END + cm(LEFT) * 5 + "|", line) == "|one two  three"
    assert text(tmp_path, END + cm("\x08"), line) == "one two  "
    assert text(tmp_path, cm(DEL), line) == "two  three"
    assert text(tmp_path, shift(END) + "x", line) == "x"
    assert text(tmp_path, END + cm("\x08") + ctrl("z"), line) == line.decode()


def test_document_start_and_end(tmp_path):
    assert text(tmp_path, cm(END) + "Z" + cm(HOME) + "A", b"1\n2\n3") == "A1\n2\n3Z"


def test_page_up_and_down(tmp_path):
    lines = "\n".join(f"{i:02}" for i in range(40)).encode()
    assert text(tmp_path, PGDN + "|", lines).split("\n")[12] == "|12"
    assert text(tmp_path, PGDN + PGDN + PGUP + "|", lines).split("\n")[12] == "|12"
    assert text(tmp_path, PGDN * 9 + "|", lines).split("\n")[39].startswith("|")
    assert text(tmp_path, PGUP + "|", lines).split("\n")[0] == "|00"


def test_double_click_selects_a_word(tmp_path):
    twice = click(40, 24) * 2
    assert text(tmp_path, twice + "X", b"hello brave world") == "X brave world"
    assert text(tmp_path, click(40, 24) + click(500, 24) + "|", b"hello brave world") == "hello brave world|"


def test_scrollbar_moves_the_view(tmp_path):
    lines = "\n".join(f"line{i:03}" for i in range(100)).encode()
    out = text(tmp_path, click(634, 340) + click(0, 24) + "|", lines)
    assert out.split("\n").index(next(l for l in out.split("\n") if "|" in l)) > 60


def x_positions(reader):
    found = {}
    for page in reader.pages:
        def visit(chunk, cm_, tm, font, size):
            if chunk.strip():
                found.setdefault(chunk.strip(), tm[4])
        page.extract_text(visitor_text=visit)
    return found


def test_pdf_alignment(tmp_path):
    reader = pdf_of(tmp_path, [("left\n", 0), ("middle\n", CENTRE), ("end", RIGHTA)])
    x = x_positions(reader)
    assert x["left"] == 72
    assert 270 < x["middle"] < 285
    assert 495 < x["end"] < 505


def test_pdf_justification(tmp_path):
    words = "alpha beta gamma delta " * 12
    reader = pdf_of(tmp_path, [(words, JUSTIFY)])
    content = reader.pages[0].get_contents().get_data().decode()
    lines = [line for line in content.split("\n") if line.startswith("BT")]
    assert len(lines) > 2
    assert all("> -" in line for line in lines[:-1])       # stretched spaces
    assert "> -" not in lines[-1]                          # last line is ragged
    assert reader.pages[0].extract_text().split() == words.split()
