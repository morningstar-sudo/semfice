"""Native files are .docf, .pptf and .excf; the names used before 0.62 still open and save alike."""
import shutil
import subprocess

from test_excel import EXE as EXCEL, table
from test_format import build, parse
from test_slides import EXE as SLIDES, build as deck
from test_word import EXE as WORD, run


def test_word_keeps_formatting_in_both_names(tmp_path):
    data = build("đậm thường", [("đậm", 1), (" thường", 0)])
    for name in ("a.docf", "b.adoc", "C.DOCF"):
        (tmp_path / name).write_bytes(data)
        code, out = run(tmp_path, "x", None, name=name)
        assert code == 0
        assert parse(out)[1][0] == ("xđậm", 1) or parse(out)[1][0][1] == 1, name     # still the native format
    code, out = run(tmp_path, "x", b"", name="t.txt")
    assert out == b"x"                                           # other names are plain text


def test_slides_and_sheets_open_old_names(tmp_path):
    old = tmp_path / "old.asld"
    old.write_bytes(deck([[dict(text="một")]]))
    out = subprocess.run([SLIDES, "outline", str(old)], capture_output=True, check=True).stdout.decode()
    assert "một" in out
    sheet = tmp_path / "s.csv"
    sheet.write_text("1,2\n", encoding="utf-8")
    new = tmp_path / "s.excf"
    subprocess.run([EXCEL, "convert", str(sheet), str(new)], check=True)
    legacy = tmp_path / "s.asht"
    shutil.copy(new, legacy)
    assert table(legacy) == table(new) == [["1", "2"]]
