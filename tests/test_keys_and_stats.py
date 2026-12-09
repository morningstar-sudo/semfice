"""Tab indents a paragraph, F5 presents, and the sheet's quick statistics."""
import os
import subprocess

from conftest import OUT
from test_format import build, doc
from test_word import text

ST_INDENT = 15
BACK, TAB, ESC, F5 = "\x08", "\t", "\x1f", "\x17"


def program(name):
    return os.path.join(OUT, name + (".exe" if os.name == "nt" else ""))


def test_tab_at_the_start_of_a_paragraph_indents(tmp_path):
    base = build("một\nhai", [("một\nhai", 0)])
    words, runs = doc(tmp_path, TAB + TAB, base)
    assert words == "một\nhai" and runs[0] == ("một\n", 2 << ST_INDENT)
    words, runs = doc(tmp_path, TAB + TAB + BACK, base)
    assert words == "một\nhai" and runs[0] == ("một\n", 1 << ST_INDENT)
    assert doc(tmp_path, TAB + BACK, base) == ("một\nhai", [("một\nhai", 0)])
    # in the middle of a paragraph it is a tab character
    assert doc(tmp_path, "a" + TAB, base)[0] == "a\tmột\nhai"


def test_backspace_still_joins_paragraphs_that_are_not_indented(tmp_path):
    # Enter then Backspace: back where it was
    base = build("ab", [("ab", 0)])
    assert doc(tmp_path, "\n" + BACK, base) == ("ab", [("ab", 0)])


def test_text_files_keep_real_tabs(tmp_path):
    assert text(tmp_path, TAB + "a", b"") == "\ta"


def test_f5_starts_the_show_and_escape_ends_it(tmp_path):
    keys, path = tmp_path / "k", tmp_path / "p.pptf"

    def run(script):
        if path.exists():
            path.unlink()
        keys.write_bytes(script.encode())
        subprocess.run([program("slides"), "--script", str(keys), str(path)], check=True, timeout=60)
        return path.read_bytes()

    typed = run("\x1bm" + "x")                       # a new slide, for something to differ from
    assert run(F5 + "\x1f" + "\x1bm" + "x") == typed
    assert run(F5 + "\x1bm" + "x" + ESC) == run("")  # editing keys do nothing during the show


def picture(tmp_path, *selection):
    (tmp_path / "t.csv").write_text("2,4\n6,x\n", encoding="utf-8")
    out = tmp_path / "o.bmp"
    done = subprocess.run([program("excel"), "render", str(tmp_path / "t.csv"), str(out), *selection], timeout=60)
    return done.returncode, (out.read_bytes() if done.returncode == 0 else b"")


def test_statistics_show_for_a_selection_of_numbers(tmp_path):
    width, height = 960, 640
    bar = lambda data: data[54 + width * 4 * (height - 24):]
    none = bar(picture(tmp_path)[1])
    one = bar(picture(tmp_path, "A1")[1])
    block = bar(picture(tmp_path, "A1:B2")[1])
    assert none == one != block
    assert picture(tmp_path, "nonsense")[0] != 0
