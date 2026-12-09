"""The input method button at the right of the status bar of Excel and Slides."""
import os
import subprocess

from conftest import OUT
from test_excel import table
from test_slides import build, parse

WINDOW = (960, 640)             # what the scripts of both programs draw


def program(name):
    return os.path.join(OUT, name + (".exe" if os.name == "nt" else ""))


def run(name, tmp_path, keys, suffix, initial=None):
    path = tmp_path / ("x." + suffix)
    if initial is not None:
        path.write_bytes(initial)
    elif path.exists():
        path.unlink()
    (tmp_path / "k").write_bytes(keys.encode())
    subprocess.run([program(name), "--script", str(tmp_path / "k"), str(path)], check=True, timeout=60)
    return path


BUTTON = "\x1d" + chr((WINDOW[0] - 40) // 8) + chr((WINDOW[1] - 10) // 8) + "\x16"


def test_excel(tmp_path):
    assert table(run("excel", tmp_path, BUTTON + "aa\n", "asht")) == [["â"]]           # Telex
    assert table(run("excel", tmp_path, BUTTON * 2 + "a6\n", "asht")) == [["â"]]       # VNI
    assert table(run("excel", tmp_path, BUTTON * 3 + "aa\n", "asht")) == [["aa"]]      # off again


def test_slides(tmp_path):
    ctrl_b = "\x1bb"                                    # a new text box, being typed into
    for presses, typed, want in ((1, "aa", "â"), (2, "a6", "â"), (3, "aa", "aa")):
        path = run("slides", tmp_path, ctrl_b + BUTTON * 0 + typed, "asld", build([[]]))
        # the button is pressed after the box exists, before typing
        path = run("slides", tmp_path, ctrl_b + BUTTON * presses + typed, "asld", build([[]]))
        assert parse(path.read_bytes())[0][0]["text"] == want
