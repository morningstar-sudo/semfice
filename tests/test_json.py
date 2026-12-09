"""--json on the headless commands, for scripts and agents."""
import json
import os
import struct
import subprocess

from conftest import OUT
from test_format import build as adoc
from test_slides import build as asld

SUFFIX = ".exe" if os.name == "nt" else ""
WORD, EXCEL, SLIDES = (os.path.join(OUT, n + SUFFIX) for n in ("word", "excel", "slides"))
AWKWARD = 'quote " backslash \ tab \t control \x01\x1f chữ Việt 👍'


def run(*args, code=0):
    done = subprocess.run([str(a) for a in args], capture_output=True, timeout=60)
    assert done.returncode == code, done.stderr
    return json.loads(done.stdout.decode("utf-8")) if code == 0 else done.stderr


def test_a_document(tmp_path):
    path = tmp_path / "d.docf"
    parts = [("Tiêu đề\n", 1 | (2 << 3) | (1 << 6)), ("mục ", 1 << 11), ("đỏ nghiêng\n", (1 << 11) | 2 | (1 << 8)),
             ("\n", 0), (AWKWARD, 4 | (1 << 18) | (3 << 15))]
    path.write_bytes(adoc("".join(p for p, _ in parts), parts) + b"PAGE" + struct.pack("<I", 3))
    plain = dict(bold=False, italic=False, underline=False, serif=False, highlight=False, size=11, colour=0)
    got = run(WORD, "read", path, "--json")
    assert (got["paper"], got["margins"], got["font"]) == ("Letter", "narrow", None)
    title, item, blank, last = got["paragraphs"]
    assert title == dict(align="center", list=None, indent=0,
                         runs=[dict(plain, text="Tiêu đề", bold=True, size=20)])
    assert item["list"] == "bullet" and item["runs"] == [dict(plain, text="mục "),
                                                         dict(plain, text="đỏ nghiêng", italic=True, colour=1)]
    assert blank["runs"] == []
    assert last == dict(align="left", list=None, indent=3,
                        runs=[dict(plain, text=AWKWARD, underline=True, serif=True)])


def test_an_empty_document_and_plain_text(tmp_path):
    (tmp_path / "e.txt").write_bytes(b"")
    assert run(WORD, "read", tmp_path / "e.txt", "--json")["paragraphs"] == [
        dict(align="left", list=None, indent=0, runs=[])]
    (tmp_path / "t.txt").write_text("a\n" * 3000, encoding="utf-8")        # more than one buffer
    got = run(WORD, "read", tmp_path / "t.txt", "--json")
    assert len(got["paragraphs"]) == 3001 and got["paragraphs"][2999]["runs"][0]["text"] == "a"


def test_a_sheet_keeps_the_types(tmp_path):
    path = tmp_path / "s.csv"
    path.write_text('1,-2.5,1e20,TRUE,false\nchữ,"a ""b"", c",,=1/0,=A1*10\n', encoding="utf-8")
    got = run(EXCEL, "query", path, "--json")
    assert got == {"rows": [[1, -2.5, 1e20, True, False],
                            ["chữ", 'a "b", c', None, {"error": "#DIV/0!"}, 10]]}
    assert run(EXCEL, "query", path, "B1:C2", "--json") == {"rows": [[-2.5, 1e20], ['a "b", c', None]]}
    assert run(EXCEL, "query", path, "Z9", "--json") == {"rows": [[None]]}
    assert b"too many" in run(EXCEL, "query", path, "A1:ZZ100000", "--json", code=1)
    run(EXCEL, "query", path, "nonsense", "--json", code=1)
    (tmp_path / "e.csv").write_text("")
    assert run(EXCEL, "query", tmp_path / "e.csv", "--json") == {"rows": [[None]]}


def test_a_presentation(tmp_path):
    path = tmp_path / "p.pptf"
    path.write_bytes(asld([[dict(type=1, x=5, y=6, w=70, h=80, text="một\n" + AWKWARD),
                            dict(type=5, x=-10, y=0, w=100, h=0)], []]))
    got = run(SLIDES, "outline", path, "--json")
    assert got == {"slides": [
        {"objects": [dict(type="text", x=5, y=6, width=70, height=80, text="một\n" + AWKWARD),
                     dict(type="arrow", x=-10, y=0, width=100, height=0, text="")]},
        {"objects": []}]}
