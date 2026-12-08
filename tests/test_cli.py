"""Headless commands, which double as integration tests (no window needed)."""
import os
import shutil
import subprocess

import pytest

from conftest import OUT
from test_word import EXE, ctrl, run


def cli(tmp_path, *args, exe=EXE):
    env = {k: v for k, v in os.environ.items() if k != "DISPLAY"}   # no GUI at all
    p = subprocess.run([exe, *map(str, args)], cwd=tmp_path, capture_output=True, timeout=60, env=env)
    assert not list(tmp_path.glob("crash-*.log"))
    return p


def test_read(tmp_path):
    doc = tmp_path / "tài liệu.txt"
    doc.write_bytes("Xin chào\r\nViệt Nam ✓\r\n".encode())
    p = cli(tmp_path, "read", doc)
    assert (p.returncode, p.stdout.decode(), p.stderr) == (0, "Xin chào\nViệt Nam ✓\n", b"")


def test_read_large_output_through_a_pipe(tmp_path):
    doc = tmp_path / "big.txt"
    data = ("một dòng khá dài để lấp đầy pipe\n" * 20000).encode()
    doc.write_bytes(data)
    assert cli(tmp_path, "read", doc).stdout == data


def test_edit(tmp_path):
    doc = tmp_path / "a.txt"
    doc.write_bytes("Cũ và cũ\r\n".encode())
    assert cli(tmp_path, "edit", doc, "cũ", "mới").returncode == 0
    assert doc.read_bytes() == "mới và mới\r\n".encode()
    p = cli(tmp_path, "edit", doc, "không có", "x")
    assert p.returncode != 0 and b"not found" in p.stderr and p.stdout == b""
    assert doc.read_bytes() == "mới và mới\r\n".encode()


def test_errors(tmp_path):
    for args in (["read", tmp_path / "missing.txt"], ["read"], ["edit"], ["export", tmp_path / "no.txt", "o.pdf"]):
        p = cli(tmp_path, *args)
        assert p.returncode != 0 and p.stderr and p.stdout == b"", args
    assert not (tmp_path / "missing.txt").exists()


def check_pdf(path, expected_lines, pages=None):
    pypdf = pytest.importorskip("pypdf")
    reader = pypdf.PdfReader(str(path), strict=True)
    if pages is not None:
        assert len(reader.pages) == pages
    got = []
    for page in reader.pages:
        got += page.extract_text().split("\n")
    assert [g.rstrip() for g in got if g.strip()] == expected_lines
    return reader


def test_export_pdf_keeps_the_text(tmp_path):
    lines = ["Tiếng Việt: Đường đi khó (không khó)!", "ắằẳẵặ ỨỪỬỮỰ đĐ", "Greek Ωμέγα, Cyrillic Жук"]
    doc = tmp_path / "v.txt"
    doc.write_text("\n".join(lines) + "\n\nlast", encoding="utf-8")
    p = cli(tmp_path, "export", doc, tmp_path / "v.pdf")
    assert p.returncode == 0, p.stderr
    reader = check_pdf(tmp_path / "v.pdf", lines + ["last"], pages=1)
    assert reader.pages[0].mediabox[2:] == [595, 842]


def test_export_wraps_and_paginates(tmp_path):
    words = " ".join(f"từ{i}" for i in range(4000))
    doc = tmp_path / "long.txt"
    doc.write_text(words, encoding="utf-8")
    assert cli(tmp_path, "export", doc, tmp_path / "long.pdf").returncode == 0
    pypdf = pytest.importorskip("pypdf")
    reader = pypdf.PdfReader(str(tmp_path / "long.pdf"), strict=True)
    assert len(reader.pages) > 3
    text = " ".join(page.extract_text() for page in reader.pages)
    assert text.split() == words.split()
    assert all(len(page.extract_text().split("\n")) <= 46 for page in reader.pages)


def test_export_empty_document(tmp_path):
    doc = tmp_path / "empty.txt"
    doc.write_bytes(b"")
    assert cli(tmp_path, "export", doc, tmp_path / "e.pdf").returncode == 0
    check_pdf(tmp_path / "e.pdf", [], pages=1)


def test_ctrl_p_exports_beside_the_file(tmp_path):
    code, _ = run(tmp_path, "hello" + ctrl("p"), name="note.txt")
    assert code == 0
    check_pdf(tmp_path / "note.pdf", ["hello"])


def test_missing_plugin_is_reported_not_fatal(tmp_path):
    for entry in ("assets",):
        shutil.copytree(os.path.join(OUT, entry), tmp_path / entry)
    alone = tmp_path / os.path.basename(EXE)
    shutil.copy2(EXE, alone)
    doc = tmp_path / "a.txt"
    doc.write_text("abc", encoding="utf-8")
    p = cli(tmp_path, "export", doc, tmp_path / "a.pdf", exe=str(alone))
    assert p.returncode != 0 and b"plugins/pdf" in p.stderr
    assert cli(tmp_path, "read", doc, exe=str(alone)).stdout == b"abc"
