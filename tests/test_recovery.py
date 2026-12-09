"""Work that was not saved comes back after a sudden stop."""
import os
import subprocess

import pytest

from conftest import OUT
from test_excel import excel
from test_ui import ui  # noqa: F401

AUTOSAVE, CRASH, RECOVER = "\x0f", "\x0b", "\x0e"


def config():
    return os.environ["SEMFICE_CONFIG_DIR"]


def forget(tag):
    for name in os.listdir(config()):
        if name.startswith("recovery-" + tag):
            os.remove(os.path.join(config(), name))


def run(program, tmp_path, keys, path):
    (tmp_path / "keys").write_bytes(keys.encode() if isinstance(keys, str) else keys)
    exe = os.path.join(OUT, program + (".exe" if os.name == "nt" else ""))
    return subprocess.run([exe, "--script", str(tmp_path / "keys"), str(path)], timeout=60, capture_output=True)


def test_word_comes_back_with_its_text_and_its_name(tmp_path):
    forget("word")
    lost = tmp_path / "lost.txt"
    assert run("word", tmp_path, "unsaved " + "work" + AUTOSAVE + CRASH, lost).returncode == 0
    assert not lost.exists()                                            # it never reached its file
    assert open(os.path.join(config(), "recovery-word.name")).read() == "1" + str(lost)
    assert os.path.exists(os.path.join(config(), "recovery-word.docf"))
    other = tmp_path / "other.txt"
    assert run("word", tmp_path, RECOVER, other).returncode == 0
    assert lost.read_text() == "unsaved work"                           # saved under its own name now


def test_nothing_is_recovered_when_nothing_was_written(tmp_path):
    forget("word")
    other = tmp_path / "plain.txt"
    other.write_text("as it was")
    assert run("word", tmp_path, RECOVER, other).returncode == 0
    assert other.read_text() == "as it was"


def test_an_unchanged_document_writes_no_copy(tmp_path):
    forget("word")
    doc = tmp_path / "same.txt"
    doc.write_text("kept")
    assert run("word", tmp_path, AUTOSAVE + CRASH, doc).returncode == 0
    assert not os.path.exists(os.path.join(config(), "recovery-word.name"))


def test_excel_comes_back(tmp_path):
    forget("excel")
    lost = tmp_path / "lost.excf"
    assert run("excel", tmp_path, "12\n" + "word\n" + AUTOSAVE + CRASH, lost).returncode == 0
    assert not lost.exists()
    other = tmp_path / "other.excf"
    assert run("excel", tmp_path, RECOVER, other).returncode == 0
    assert [r for r in excel_rows(lost)] == [["12"], ["word"]]


def excel_rows(path):
    import csv
    import io
    out = subprocess.run([os.path.join(OUT, "excel" + (".exe" if os.name == "nt" else "")), "query", str(path)],
                         capture_output=True, timeout=30).stdout.decode()
    return list(csv.reader(io.StringIO(out)))


def test_slides_come_back(tmp_path):
    from test_slides import ctrl, parse
    forget("slides")
    lost = tmp_path / "lost.pptf"
    assert run("slides", tmp_path, ctrl("b") + "hello" + AUTOSAVE + CRASH, lost).returncode == 0
    assert not lost.exists()
    other = tmp_path / "other.pptf"
    assert run("slides", tmp_path, RECOVER, other).returncode == 0
    assert [o["text"] for o in parse(lost.read_bytes())[0]] == ["hello"]


def test_the_library_notes_clears_and_reports(ui):  # noqa: F811
    import ctypes
    if os.name != "nt":
        pytest.skip("a library loaded by ctypes has no environment to find the settings folder in")
    ui.of_recovery_note.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    ui.of_recovery_clear.argtypes = [ctypes.c_char_p]
    ui.of_recovery_pending.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p]
    ui.of_recovery_data_path.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    ui.of_recovery_data_path.restype = ctypes.c_char_p
    forget("lib")
    out = ctypes.create_string_buffer(4200)
    assert ui.of_recovery_pending(b"lib", b".x", out) == 0
    path = ui.of_recovery_data_path(b"lib", b".x")
    assert path.endswith(b"recovery-lib.x")
    open(path, "wb").write(b"copy")
    ui.of_recovery_note(b"lib", b"C:/docs/a.txt")
    assert ui.of_recovery_pending(b"lib", b".x", out) == 1 and out.value == b"C:/docs/a.txt"
    ui.of_recovery_note(b"lib", b"")                             # a document without a name
    assert ui.of_recovery_pending(b"lib", b".x", out) == 1 and out.value == b""
    ui.of_recovery_clear(b"lib")
    assert ui.of_recovery_pending(b"lib", b".x", out) == 0
