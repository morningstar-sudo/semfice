"""The menu of a right click, in Word, Excel and Slides."""
import os

from test_excel import ENTER, script, table
from test_slides import RECT, build, edit as slides_edit, parse
from test_sort import sheet_of
from test_word import RIBBON, ctrl, run

RIGHT = "\x18"


def right(x, y):
    return RIGHT + chr(x // 8) + chr(y // 8)


def tap(x, y):
    return "\x1d" + chr(x // 8) + chr(y // 8) + "\x16"


# ----------------------------------------------------------------------------- Excel
def rows():
    return [[f"r{r}c{c}" for c in range(3)] for r in range(6)]


# the menu opens at the pointer: items are 26 high from 4 below the top, the rule after Paste is 9
def item_y(top, index):
    tops = [4, 30, 56, 82, 91, 117, 143, 169, 195, 204]           # Cut Copy Paste rule Insert-row ...
    return top + tops[index] + 10


def test_excel_delete_row_from_the_menu(tmp_path):
    sheet_of(tmp_path, rows())
    keys = right(200, 184) + tap(208, item_y(184, 5))                # row 3 (index 2): Delete row
    got = table(script(tmp_path, keys))
    assert [r[0] for r in got] == ["r0c0", "r1c0", "r3c0", "r4c0", "r5c0"]


def test_excel_copy_and_paste_from_the_menu(tmp_path):
    sheet_of(tmp_path, rows())
    keys = (right(72, 136) + tap(80, item_y(136, 1))                 # A1: Copy
            + right(200, 136) + tap(208, item_y(136, 2)))            # B1... Paste
    got = table(script(tmp_path, keys))
    assert got[0][1] == "r0c0"


def test_a_click_elsewhere_only_closes_it(tmp_path):
    sheet_of(tmp_path, rows())
    keys = right(200, 184) + tap(700, 560)
    assert table(script(tmp_path, keys)) == rows()
    assert table(script(tmp_path, right(200, 184) + "x" + ENTER))[2][1] == "x"        # a key closes it too (the cell was chosen)


# ---------------------------------------------------------------------------- Slides
def test_slides_cut_and_paste_from_the_menu(tmp_path):
    deck = build([[dict(type=RECT, x=100, y=100, w=400, h=150, colour=4, text="chữ")]])
    cut = slides_edit(tmp_path, right(304, 200) + tap(304, 200 + 4 + 10), deck)
    assert cut == [[]]
    pasted = slides_edit(tmp_path, right(304, 200) + tap(304, 200 + 4 + 10) + right(504, 400) + tap(504, 400 + 56 + 10), deck)
    assert [o["text"] for o in pasted[0]] == ["chữ"]


def test_slides_bring_to_front_from_the_menu(tmp_path):
    deck = build([[dict(type=RECT, x=100, y=100, w=400, h=150, colour=4, text="back"),
                   dict(type=RECT, x=300, y=100, w=400, h=150, colour=2, text="front")]])
    # right click on the one at the back (only it is there at the left) and bring it to the front
    done = slides_edit(tmp_path, right(304, 200) + tap(308, 200 + 4 + 26 * 3 + 9 + 10), deck)
    assert [o["text"] for o in done[0]] == ["front", "back"]


# ------------------------------------------------------------------------------ Word
def word_right(x, y):
    return RIGHT + chr(x // 8) + chr((y + RIBBON) // 4)


def word_tap(x, y):
    return "\x1d" + chr(x // 8) + chr((y + RIBBON) // 4)


def test_word_cut_from_the_menu(tmp_path):
    keys = ctrl("a") + word_right(20, 10) + word_tap(30, 10 + 4 + 12)
    code, data = run(tmp_path, keys, b"all of this goes\n", name="m.txt")
    assert code == 0 and data == b""
