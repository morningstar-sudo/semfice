"""New, Open, Save, Save as and the self-drawn dialogs."""
import os
import subprocess

import pytest

from conftest import OUT
from test_word import EXE, ENTER, BACK, END, UP, DOWN, ctrl

ESC, CLOSE, SAVEAS = "\x1f", "\x11", "\x12"
NEW, OPEN, SAVE = ctrl("n"), ctrl("o"), ctrl("s")

# the script view is 640 x 480: question box 90..550 x 175..305, buttons at y 265
Q_Y = 265 + 14
Q_SAVE, Q_DONT, Q_CANCEL = (234 + 48, Q_Y), (338 + 48, Q_Y), (442 + 48, Q_Y)


def press(point):
    x, y = point
    return "\x1d" + chr(x // 8) + chr(y // 4)


def session(tmp_path, keys, start=None):
    """Run a key script; `start` is the file given on the command line."""
    script = tmp_path / "keys.bin"
    script.write_bytes(keys.encode())
    target = str(tmp_path / start) if start else ""
    args = [EXE, "--script", str(script)] + ([target] if target else [])
    p = subprocess.run(args, cwd=tmp_path, timeout=30)
    assert not list(tmp_path.glob("crash-*.log"))
    return p.returncode


def put(tmp_path, name, text):
    path = tmp_path / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def get(tmp_path, name):
    return (tmp_path / name).read_text(encoding="utf-8")


def names(tmp_path):
    return sorted(p.name for p in tmp_path.iterdir() if p.name != "keys.bin")


def test_save_as_for_an_untitled_document(tmp_path):
    assert session(tmp_path, "hello" + SAVE + "new.txt" + ENTER) == 0
    assert get(tmp_path, "new.txt") == "hello"


def test_save_as_adds_the_native_extension(tmp_path):
    assert session(tmp_path, "x" + SAVE + "báo cáo" + ENTER) == 0
    assert (tmp_path / "báo cáo.docf").read_bytes().startswith(b"SFDOC1")


def test_save_as_keeps_the_original_and_changes_format(tmp_path):
    put(tmp_path, "a.txt", "one")
    assert session(tmp_path, END + "!" + SAVEAS + BACK * 10 + "b.docf" + ENTER, "a.txt") == 0
    assert get(tmp_path, "a.txt") == "one"
    assert (tmp_path / "b.docf").read_bytes().startswith(b"SFDOC1")
    # from .docf back to plain text: the new name decides
    assert session(tmp_path, SAVEAS + BACK * 10 + "c.txt" + ENTER, "b.docf") == 0
    assert get(tmp_path, "c.txt") == "one!"


def test_replacing_an_existing_file_asks_first(tmp_path):
    put(tmp_path, "old.txt", "keep me")
    go = "new" + SAVE + "old.txt" + ENTER
    assert session(tmp_path, go + ESC + ESC) == 0          # no, then cancel
    assert get(tmp_path, "old.txt") == "keep me"
    assert session(tmp_path, go + ENTER) == 0              # replace
    assert get(tmp_path, "old.txt") == "new"


def test_cancelling_save_as_writes_nothing(tmp_path):
    assert session(tmp_path, "abc" + SAVE + "no.txt" + ESC) == 0
    assert names(tmp_path) == []


def test_open_by_typing_a_name(tmp_path):
    put(tmp_path, "a.txt", "first")
    put(tmp_path, "b.txt", "second")
    assert session(tmp_path, OPEN + "b.txt" + ENTER + END + "!", "a.txt") == 0
    assert (get(tmp_path, "a.txt"), get(tmp_path, "b.txt")) == ("first", "second!")


def test_open_from_the_list_and_a_subfolder(tmp_path):
    put(tmp_path, "sub/inner.txt", "inside")
    put(tmp_path, "zzz.txt", "z")
    (tmp_path / "keys.bin").write_bytes(b"")
    # folders sort first: sub/, then keys.bin, zzz.txt
    assert session(tmp_path, OPEN + DOWN + ENTER + DOWN + ENTER + END + "!") == 0
    assert get(tmp_path, "sub/inner.txt") == "inside!"


def test_going_up_from_a_folder(tmp_path):
    put(tmp_path, "sub/s.txt", "s")
    put(tmp_path, "top.txt", "top")
    assert session(tmp_path, OPEN + BACK + "top.txt" + ENTER + END + "?", "sub/s.txt") == 0
    assert get(tmp_path, "top.txt") == "top?"
    assert session(tmp_path, OPEN + ".." + ENTER + "top.txt" + ENTER + END + ".", "sub/s.txt") == 0
    assert get(tmp_path, "top.txt") == "top?."


def test_open_a_missing_or_unreadable_file_keeps_the_document(tmp_path):
    put(tmp_path, "a.txt", "mine")
    (tmp_path / "bad.txt").write_bytes(b"\xff\xfe")
    assert session(tmp_path, OPEN + "nothing.txt" + ENTER + ESC + END + "1", "a.txt") == 0
    assert session(tmp_path, OPEN + "bad.txt" + ENTER + END + "2", "a.txt") == 0
    assert get(tmp_path, "a.txt") == "mine12"
    assert (tmp_path / "bad.txt").read_bytes() == b"\xff\xfe"


@pytest.mark.parametrize("command,follow", [(NEW, "next" + SAVE + "n.txt" + ENTER),
                                            (OPEN, "b.txt" + ENTER)])
def test_unsaved_changes_are_asked_about(tmp_path, command, follow):
    put(tmp_path, "b.txt", "bee")
    # Enter answers "Save"
    put(tmp_path, "a.txt", "a")
    assert session(tmp_path, END + "+" + command + ENTER + follow, "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a+"
    # "Don't save"
    put(tmp_path, "a.txt", "a")
    (tmp_path / "n.txt").unlink(missing_ok=True)
    assert session(tmp_path, END + "+" + command + press(Q_DONT) + follow, "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a"
    # "Cancel": still editing a.txt, which the script saves at the end
    assert session(tmp_path, END + "+" + command + press(Q_CANCEL) + "?", "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a+?"


def test_new_without_changes_needs_no_question(tmp_path):
    put(tmp_path, "a.txt", "a")
    assert session(tmp_path, NEW + "fresh" + SAVE + "f.txt" + ENTER, "a.txt") == 0
    assert (get(tmp_path, "a.txt"), get(tmp_path, "f.txt")) == ("a", "fresh")


def test_closing_with_changes(tmp_path):
    put(tmp_path, "a.txt", "a")
    assert session(tmp_path, END + "1" + CLOSE + press(Q_DONT), "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a"
    assert session(tmp_path, END + "2" + CLOSE + press(Q_SAVE) + "ignored", "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a2"
    assert session(tmp_path, END + "3" + CLOSE + ESC + "4", "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a234"


def test_closing_an_untitled_document_asks_for_a_name(tmp_path):
    assert session(tmp_path, "draft" + CLOSE + ENTER + "d.txt" + ENTER) == 0
    assert get(tmp_path, "d.txt") == "draft"


def test_shortcuts_and_typing_stay_in_the_dialog(tmp_path):
    put(tmp_path, "a.txt", "a")
    assert session(tmp_path, OPEN + "zz" + ctrl("a") + ctrl("v") + ESC + END + "!", "a.txt") == 0
    assert get(tmp_path, "a.txt") == "a!"


def test_many_files_scroll(tmp_path):
    for i in range(60):
        put(tmp_path, f"f{i:02}.txt", str(i))
    (tmp_path / "keys.bin").write_bytes(b"")
    assert session(tmp_path, OPEN + DOWN * 41 + UP + ENTER + END + "*") == 0
    assert get(tmp_path, "f39.txt") == "39*"
