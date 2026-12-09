"""Sort A-Z and Z-A in the spreadsheet."""
import random

import pytest

from test_excel import DOWN, LEFT, RIGHT, ctrl, excel, script, shift, table
from test_ui import buttons, ui  # noqa: F401

AZ, ZA = 79, 80
UNDO = ctrl("z")


@pytest.fixture
def press(ui):  # noqa: F811
    def keys(command):
        ui.of_ui_set_profile(2)
        ui.of_ui_set_tab(0)
        x, y = buttons(ui, 960)[command]
        ui.of_ui_set_profile(0)
        return "\x1d" + chr((x + 4) // 8) + chr((y + 4) // 8) + "\x16"
    return keys


def sheet_of(tmp_path, rows):
    """A .asht with these rows, made through the CSV import."""
    source = tmp_path / "in.csv"
    source.write_text("".join(",".join(r) + "\n" for r in rows), encoding="utf-8", newline="\n")
    path = tmp_path / "s.asht"
    excel("convert", source, path)
    return path


def run(tmp_path, rows, keys):
    sheet_of(tmp_path, rows)
    return table(script(tmp_path, keys))


def test_numbers_then_text_with_blanks_last(tmp_path, press):
    rows = [["10"], ["b"], ["2"], ["A"], [""], ["-1"], ["TRUE"], ["đ"]]
    assert run(tmp_path, rows, shift(DOWN) * 7 + press(AZ)) == [
        ["-1"], ["2"], ["10"], ["A"], ["b"], ["đ"], ["TRUE"]]
    assert run(tmp_path, rows, shift(DOWN) * 7 + press(ZA)) == [
        ["TRUE"], ["đ"], ["b"], ["A"], ["10"], ["2"], ["-1"]]


def test_the_block_moves_whole_rows_and_keeps_its_header(tmp_path, press):
    rows = [["Tên", "Điểm"], ["Bình", "7"], ["an", "9"], ["Chi", "8"]]
    assert run(tmp_path, rows, DOWN + press(AZ)) == [["Tên", "Điểm"], ["an", "9"], ["Bình", "7"], ["Chi", "8"]]
    # by the other column
    assert run(tmp_path, rows, RIGHT + DOWN + press(ZA)) == [["Tên", "Điểm"], ["an", "9"], ["Chi", "8"], ["Bình", "7"]]
    assert run(tmp_path, rows, DOWN + press(AZ) + UNDO) == rows


def test_equal_keys_keep_their_order(tmp_path, press):
    rows = [["1", "a"], ["0", "b"], ["1", "c"], ["0", "d"]]
    # select A1:B4 from B1, so that the cursor (the key) ends in column A
    assert run(tmp_path, rows, RIGHT + shift(LEFT) + shift(DOWN) * 3 + press(AZ)) == [
        ["0", "b"], ["0", "d"], ["1", "a"], ["1", "c"]]


def test_formulas_follow_their_row(tmp_path, press):
    rows = [["3", "=A1*10", "=$A$1"], ["1", "=A2*10", "=$A$1"], ["2", "=A3*10", "=$A$1"]]
    path = sheet_of(tmp_path, rows)
    path = script(tmp_path, press(AZ))
    assert table(path) == [["1", "10", "1"], ["2", "20", "1"], ["3", "30", "1"]]
    # the relative reference still points at the row it is on
    assert excel("eval", path, "--set", "A3=50", "--get", "B3") == "500\n"


@pytest.mark.parametrize("seed", range(3))
def test_random_columns_like_python(tmp_path, press, seed):
    rng = random.Random(seed)
    values = [rng.choice([str(rng.randrange(-99, 999)), rng.choice("abcdeABCDE") + rng.choice("xyz")])
              for _ in range(120)]
    rows = [[v, str(i)] for i, v in enumerate(values)]
    got = run(tmp_path, rows, press(AZ))

    def key(row):
        try:
            return 0, float(row[0]), ""
        except ValueError:
            return 1, 0.0, row[0].lower()

    assert got == sorted(rows, key=key)


# ------------------------------------------------ the formula bar's buttons
def bar(x):
    return "\x1d" + chr(x // 8) + chr(94 // 8) + "\x16"


CANCEL, ACCEPT, FX, FIELD = bar(76), bar(100), bar(124), bar(300)


def test_accept_cancel_and_fx(tmp_path):
    assert table(script(tmp_path, "12" + ACCEPT)) == [["12"]]
    assert table(script(tmp_path, "12" + CANCEL, name="b.asht")) == []
    assert table(script(tmp_path, "7\n" + "UP".replace("UP", "\x03") + "12" + CANCEL, name="c.asht")) == [["7"]]
    assert table(script(tmp_path, FX + "1+2\n", name="d.asht")) == [["3"]]
    # on a cell that has something, fx edits what is there
    assert table(script(tmp_path, "=4*5\n\x03" + FX + "+1\n", name="e.asht")) == [["21"]]
    # the field below the buttons still starts editing
    assert table(script(tmp_path, "9\n\x03" + FIELD + "\x08" + "8\n", name="f.asht")) == [["8"]]
