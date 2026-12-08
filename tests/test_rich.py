"""Text colour, bullet and numbered lists, line spacing and zoom."""
import ctypes

import pytest

from test_format import build, doc, parse, pdf_of
from test_ui import TAB, buttons, press, ui  # noqa: F401
from test_word import END, ENTER, ctrl, click, shift, RIGHT

BULLET, NUMBER = 1 << 11, 2 << 11
BULLETS, NUMBERS, SPACING, ZOOMIN, ZOOMOUT, COLOUR = 24, 25, 26, 27, 28, 32


@pytest.fixture
def ribbon(ui):  # noqa: F811
    """Script keys that open a tab and press one of its buttons."""
    def keys(command):
        tab = 2 if command in (ZOOMIN, ZOOMOUT, 31, 72, 73, 74, 75) else 3   # the View tab
        ui.of_ui_set_tab(tab)
        at = buttons(ui, 800)
        ui.of_ui_set_tab(0)
        home = buttons(ui, 640)
        return press(home[TAB + tab]) + press(at[command])
    return keys


def test_text_colour(tmp_path, ribbon):
    base = build("red and blue", [("red and blue", 0)])
    keys = shift(RIGHT) * 3 + ribbon(COLOUR + 1)
    assert doc(tmp_path, keys, base)[1] == [("red", 1 << 8), (" and blue", 0)]
    assert doc(tmp_path, keys + ribbon(COLOUR), base)[1] == [("red and blue", 0)]
    (tmp_path / "d.adoc").unlink()
    assert doc(tmp_path, ribbon(COLOUR + 4) + "xanh") == ("xanh", [("xanh", 4 << 8)])


def test_lists_toggle_on_paragraphs(tmp_path, ribbon):
    base = build("a\nb\nc", [("a\nb\nc", 0)])
    assert doc(tmp_path, ribbon(BULLETS), base)[1] == [("a\n", BULLET), ("b\nc", 0)]
    assert doc(tmp_path, ctrl("a") + ribbon(NUMBERS), base)[1] == [("a\nb\nc", NUMBER)]
    assert doc(tmp_path, ribbon(BULLETS) + ribbon(BULLETS), base)[1] == [("a\nb\nc", 0)]
    assert doc(tmp_path, ribbon(BULLETS) + ribbon(NUMBERS), base)[1] == [("a\n", NUMBER), ("b\nc", 0)]


def test_enter_continues_a_list_and_an_empty_item_ends_it(tmp_path, ribbon):
    (tmp_path / "d.adoc").unlink(missing_ok=True)
    keys = ribbon(BULLETS) + "one" + ENTER + "two" + ENTER + ENTER + "after"
    assert doc(tmp_path, keys) == ("one\ntwo\nafter", [("one\ntwo\n", BULLET), ("after", 0)])


def test_line_spacing_cycles(tmp_path, ribbon):
    base = build("x", [("x", 0)])
    for presses, code in [(1, 1), (2, 2), (3, 3), (4, 0)]:
        assert doc(tmp_path, ribbon(SPACING) * presses, base)[1] == [("x", code << 13)]


def test_spacing_moves_the_lines(tmp_path):
    spaced = build("a\nb\nc\nd", [("a\nb\nc\nd", 3 << 13)])     # double
    assert doc(tmp_path, click(0, 100) + "|", spaced)[0] == "a\n|b\nc\nd"
    plain = build("a\nb\nc\nd", [("a\nb\nc\nd", 0)])
    assert doc(tmp_path, click(0, 100) + "|", plain)[0] == "a\nb\nc\n|d"


def test_zoom_changes_wrapping_but_not_the_file(tmp_path, ribbon):
    words = "word " * 60
    base = build(words, [(words, 0)])
    normal = doc(tmp_path, click(616, 24) + "|", base)[0].index("|")
    big = doc(tmp_path, ribbon(ZOOMIN) * 9 + click(616, 24) + "|", base)[0].index("|")
    small = doc(tmp_path, ribbon(ZOOMOUT) * 9 + click(616, 24) + "|", base)[0].index("|")
    assert big < normal < small
    assert doc(tmp_path, ribbon(ZOOMIN), base) == (words, [(words, 0)])


def test_pdf_colour_lists_and_spacing(tmp_path):
    reader = pdf_of(tmp_path, [("đỏ\n", 1 << 8), ("táo\ncam\n", BULLET), ("một\nhai\n", NUMBER),
                               ("thường\n", 0), ("lại một", NUMBER)])
    lines = [line.strip() for line in reader.pages[0].extract_text().split("\n") if line.strip()]
    flat = " ".join(lines)
    for expected in ["\u2022 táo", "\u2022 cam", "1. một", "2. hai", "1. lại một"]:
        assert expected.replace(" ", "") in flat.replace(" ", ""), (expected, lines)
    assert b"0.753 0 0 rg" in reader.pages[0].get_contents().get_data()


def test_pdf_double_spacing_fits_half_as_many_lines(tmp_path):
    single = pdf_of(tmp_path, [("x\n" * 100, 0)])
    double = pdf_of(tmp_path, [("x\n" * 100, 3 << 13)])
    assert (len(single.pages), len(double.pages)) == (3, 5)


INDENT, OUTDENT = 29, 30
STEP = 1 << 15


def test_indent_and_outdent_whole_paragraphs(tmp_path, ribbon):
    base = build("a\nb\nc", [("a\nb\nc", 0)])
    assert doc(tmp_path, ribbon(INDENT), base)[1] == [("a\n", STEP), ("b\nc", 0)]
    assert doc(tmp_path, ribbon(INDENT) * 2 + ribbon(OUTDENT), base)[1] == [("a\n", STEP), ("b\nc", 0)]
    assert doc(tmp_path, ctrl("a") + ribbon(INDENT) * 9, base)[1] == [("a\nb\nc", 7 * STEP)]   # at most 7
    assert doc(tmp_path, ribbon(OUTDENT), base)[1] == [("a\nb\nc", 0)]
    assert doc(tmp_path, ribbon(INDENT) + ctrl("z"), base)[1] == [("a\nb\nc", 0)]
    # indent goes with the other paragraph settings
    assert doc(tmp_path, ribbon(BULLETS) + ribbon(INDENT), base)[1][0] == ("a\n", BULLET | STEP)


def test_clicks_follow_the_indent(tmp_path):
    (tmp_path / "d.adoc").write_bytes(build("ab", [("ab", 3 * STEP)]))
    # the text starts 120 pixels in: a click left of it lands at its start
    assert doc(tmp_path, click(100, 24) + "|")[0] == "|ab"
    (tmp_path / "d.adoc").write_bytes(build("ab", [("ab", 3 * STEP)]))
    assert doc(tmp_path, click(600, 24) + "|")[0] == "ab|"


def test_indented_text_wraps_earlier_and_is_indented_in_the_pdf(tmp_path):
    words = "mot hai ba bon nam " * 12
    plain = pdf_of(tmp_path, [(words, 0)]).pages[0]
    deep = pdf_of(tmp_path, [(words, 4 * STEP)]).pages[0]
    count = lambda page: page.get_contents().get_data().count(b" TJ")
    assert count(deep) > count(plain)
    assert b"BT 72.000 " in plain.get_contents().get_data()
    assert b"BT 168.000 " in deep.get_contents().get_data()               # 72 + 4 x 24
