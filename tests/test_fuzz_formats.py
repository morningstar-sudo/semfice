"""Damaged files that use the newer parts of the formats: frozen panes, merges,
fonts, wrapped and sized cells, outlines, bullets, backgrounds, tables."""
import struct

from test_fuzz import EXCEL, SLIDES, WORD, adoc, asld, run_rounds


def rec(row, column, kind, payload=b""):
    return struct.pack("<IIII", row, column, kind, len(payload)) + payload


def sheet():
    records = []
    for r in range(6):
        for c in range(4):
            text = f"r{r}c{c} text that is long enough to wrap".encode()
            records.append(rec(r, c, 2, text))
            records.append(rec(r, c, 4, struct.pack("<I", (r + c) % 4 << 21 | 0x100000 | (c % 3) << 23 | 0x2000000)))
    records.append(rec(0, 0, 1, struct.pack("<d", 3.5)))
    records.append(rec(2, 1, 3, struct.pack("<I", 150)))
    records.append(rec(1, 0, 5, struct.pack("<I", 66)))
    records.append(rec(1, 1, 9))                                   # frozen panes
    records.append(rec(2, 2, 10, struct.pack("<II", 4, 3)))        # a merge
    records.append(rec(0, 0, 11, b"Noto Serif"))                   # the family
    records.append(rec(2, 3, 14))                                  # hidden rows
    records.append(rec(5, 5, 14))
    records.append(rec(0, 0, 13))                                  # portrait pages
    records.append(rec(0, 5, 12, struct.pack("<7I", 1, 380, 230, 0, 0, 5, 3)))   # a column chart
    records.append(rec(8, 1, 12, struct.pack("<7I", 2, 300, 200, 0, 1, 5, 1)))   # a line chart
    return b"SFSHT1\0\0" + struct.pack("<Q", len(records)) + b"".join(records)


def test_sheets_with_merges_fonts_and_new_styles(tmp_path):
    run_rounds(tmp_path, 21, EXCEL, lambda p: ["query", p], "n.excf", [sheet()])


def test_sheets_through_pdf_export(tmp_path):
    run_rounds(tmp_path, 22, EXCEL, lambda p: ["export", p, str(tmp_path / "o.pdf")], "n.excf", [sheet()])


def test_presentations_with_the_new_fields(tmp_path):
    flags = 0x4000 | (2 << 15) | 0x40000 | 0x80000 | (1 << 9) | (5 << 11) | 0x40
    base = asld([[dict(text="one\ntwo", colour=4 | flags), dict(type=1, text="", colour=0x40000)], [dict(text="x")]])
    full = base + b"NOTE" + struct.pack("<I", 8) + struct.pack("<I", 0) + struct.pack("<I", 0)
    with_font = base + b"FONT" + struct.pack("<I", 10) + b"Noto Serif" + b"BACK" + struct.pack("<I", 1) + bytes([3])
    run_rounds(tmp_path, 23, SLIDES, lambda p: ["render", p, str(tmp_path / "o.bmp")], "n.pptf", [base, full, with_font])


def test_documents_with_tables(tmp_path):
    text = "Name\tQ1\tQ2\nPens\t1\t2\n\t\t\nplain\n" * 5
    sample = adoc(text, [(text, 0)])
    marked = sample + b"PGNO" + struct.pack("<I", 1) + b"HEAD" + struct.pack("<I", 6) + b"Header" + b"FOOT" + struct.pack("<I", 4) + b"Foot"
    run_rounds(tmp_path, 26, WORD, lambda p: ["export", p, str(tmp_path / "m.pdf")], "m.docf", [marked])
    run_rounds(tmp_path, 24, WORD, lambda p: ["read", p, "--markdown"], "t.docf", [sample])
    run_rounds(tmp_path, 25, WORD, lambda p: ["export", p, str(tmp_path / "o.pdf")], "t.docf", [sample])


def test_documents_full_of_web_addresses(tmp_path):
    text = ("see https://example.com/a/b?c=d, (http://x.example/y) <https://z.example> and http://\n"
            "https://" + "a" * 1200 + " https://short.example/" + "/" * 60 + "\nHTTP://UPPER.EXAMPLE/X. 'https://q.example'\n")
    sample = adoc(text, [(text, 0)])
    run_rounds(tmp_path, 27, WORD, lambda p: ["render", p, str(tmp_path / "w.bmp")], "w.docf", [sample])
