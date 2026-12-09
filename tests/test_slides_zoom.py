"""Zoom in the status bar of Slides: the slide grows on screen, the file does not change."""
from test_slides import DEL, RECT, build, edit, parse

PLUS = "\x1d" + chr(812 // 8) + chr(628 // 8) + "\x16"
MINUS = "\x1d" + chr(696 // 8) + chr(628 // 8) + "\x16"
# 960 x 640: the slide is 776 pixels wide at 100%, from x 172 and y 100; its corner
# box (0,0)-(100,56) is on screen at (172..253, 100..145)
CORNER = "\x1d" + chr(200 // 8) + chr(120 // 8) + "\x16"


def deck():
    return build([[dict(type=RECT, x=0, y=0, w=100, h=56, colour=0, text="a")]])


def test_at_100_percent_the_corner_box_is_there(tmp_path):
    assert edit(tmp_path, CORNER + DEL, deck()) == [[]]


def test_zoomed_in_the_corner_is_off_the_left_edge(tmp_path):
    # at 125% the slide is 970 wide and centred: its corner is left of the click
    assert [o["text"] for o in edit(tmp_path, PLUS + CORNER + DEL, deck())[0]] == ["a"]


def test_zooming_out_and_in_again_is_the_same_view(tmp_path):
    assert edit(tmp_path, PLUS + MINUS + CORNER + DEL, deck()) == [[]]


def test_zoom_is_not_saved(tmp_path):
    zoomed = edit(tmp_path, PLUS + PLUS, deck())
    assert zoomed == parse(deck())
