"""Installed fonts: scanning folders, names and embedding rights."""
import os
import shutil
import subprocess

import pytest

from conftest import OUT, ROOT

FONTS = os.path.join(ROOT, "assets", "fonts")
STYLES = ("Regular", "Bold", "Italic", "BoldItalic")


def make_fonts(folder):
    """Noto Serif as it is, plus "Thử Nghiệm" (embeddable) and "Cấm Nhúng"
    (restricted), in nested folders with things that are not fonts."""
    from fontTools.ttLib import TTFont
    (folder / "sâu" / "hơn").mkdir(parents=True)
    for style in STYLES:
        shutil.copy(os.path.join(FONTS, f"NotoSerif-{style}.ttf"), folder / "sâu" / f"serif-{style}.TTF")
    for family, rights, where in (("Thử Nghiệm", 0, folder / "sâu" / "hơn" / "thu.ttf"),
                                  ("Cấm Nhúng", 2, folder / "cam.ttf")):
        font = TTFont(os.path.join(FONTS, "NotoSans-Bold.ttf"))
        for record in font["name"].names:
            if record.nameID == 1:
                record.string = family
            if record.nameID == 6:
                record.string = "ThuNghiem" if not rights else "CamNhung"
        font["OS/2"].fsType = rights
        font["OS/2"].fsSelection = 64                      # regular
        font.save(where)
    (folder / "not a font.ttf").write_bytes(b"nope")
    (folder / "readme.txt").write_text("x")


def scan(folder):
    """`word fonts`: name, may be embedded, the file of each style."""
    word = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
    env = dict(os.environ)
    if folder is None:
        env.pop("SEMFICE_FONT_DIR", None)
    else:
        env["SEMFICE_FONT_DIR"] = str(folder)
    done = subprocess.run([word, "fonts"], capture_output=True, env=env, timeout=120)
    assert done.returncode == 0, done.stderr
    rows = []
    for line in done.stdout.decode("utf-8").splitlines():
        name, embed, *files = line.split("	")
        rows.append((name, embed, [f.replace("\\", "/").rsplit("/", 1)[-1] for f in files]))
    return rows


def test_a_folder_of_fonts(tmp_path):
    make_fonts(tmp_path)
    serif = [f"serif-{style}.TTF" for style in STYLES]
    assert scan(tmp_path) == [
        ("Cấm Nhúng", "no", ["cam.ttf"] * 4),
        ("Noto Serif", "yes", serif),
        ("Thử Nghiệm", "yes", ["thu.ttf"] * 4),
    ]


def test_a_family_without_a_regular_face(tmp_path):
    shutil.copy(os.path.join(FONTS, "NotoSerif-Italic.ttf"), tmp_path / "only-italic.ttf")
    assert scan(tmp_path) == [("Noto Serif", "yes", ["only-italic.ttf"] * 4)]


def collection(path, *names):
    from fontTools.ttLib import TTCollection, TTFont
    bundle = TTCollection()
    bundle.fonts = [TTFont(os.path.join(FONTS, name)) for name in names]
    bundle.save(path)


def test_faces_of_a_collection(tmp_path):
    collection(tmp_path / "bộ.ttc", "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf", "NotoSans-Italic.ttf")
    assert scan(tmp_path) == [
        ("Noto Sans", "yes", ["bộ.ttc|2"] * 4),
        ("Noto Serif", "yes", ["bộ.ttc|0", "bộ.ttc|1", "bộ.ttc|0", "bộ.ttc|0"]),
    ]


def test_damaged_collections_are_skipped(tmp_path):
    collection(tmp_path / "good.ttc", "NotoSerif-Regular.ttf")
    data = (tmp_path / "good.ttc").read_bytes()
    (tmp_path / "good.ttc").unlink()
    for number, bad in enumerate([data[:40], data[:8] + b"\xff\xff\xff\xff" + data[12:],
                                  data[:12] + b"\x7f\xff\xff\xff" + data[16:], b"ttcf", b""]):
        (tmp_path / f"{number}.ttc").write_bytes(bad)
    assert scan(tmp_path) == []


def test_a_collection_looks_like_the_loose_files(tmp_path):
    loose, packed = tmp_path / "loose", tmp_path / "packed"
    loose.mkdir()
    packed.mkdir()
    names = ["NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf"]
    for name in names:
        shutil.copy(os.path.join(FONTS, name), loose / name)
    collection(packed / "serif.ttc", *names)
    word = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
    text = "Chữ thường và đậm"
    path = tmp_path / "d.adoc"
    from test_format import build
    raw = "Noto Serif".encode()
    path.write_bytes(build(text, [(text[:11], 0), (text[11:], 1)]) + b"FONT" + len(raw).to_bytes(4, "little") + raw)
    results = []
    for folder in (loose, packed):
        env = dict(os.environ, SEMFICE_FONT_DIR=str(folder))
        subprocess.run([word, "render", str(path), str(tmp_path / "r.bmp")], env=env, check=True)
        subprocess.run([word, "export", str(path), str(tmp_path / "r.pdf")], env=env, check=True)
        results.append(((tmp_path / "r.bmp").read_bytes(), (tmp_path / "r.pdf").read_bytes()))
    assert results[0][0] == results[1][0]
    pypdf = pytest.importorskip("pypdf")
    page = pypdf.PdfReader(str(tmp_path / "r.pdf"), strict=True).pages[0]
    assert page.extract_text().split() == text.split()
    assert sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values()) == [
        "/SEMFIC+NotoSerif", "/SEMFIC+NotoSerif-Bold"]


def test_an_empty_or_missing_folder(tmp_path):
    assert scan(tmp_path) == []
    assert scan(tmp_path / "nowhere") == []


def test_the_system_folders_are_readable():
    rows = scan(None)
    assert all(len(files) == 4 and all(files) for _, _, files in rows)
    if os.name == "nt":
        assert any(name == "Arial" for name, _, _ in rows), rows[:20]


# ---------------------------------------------------------------- in Word
from test_format import build  # noqa: E402
from test_rich import ribbon  # noqa: E402,F401
from test_ui import ui  # noqa: E402,F401
from test_word import EXE, click  # noqa: E402

FONT_BUTTON = 74
TEXT = "Hamburgefonstiv Việt ngữ"


def row(number):
    """Click a row of the font list (0: built in, then families by name)."""
    return click(210, 4 + 22 * number + 8)


def tail(name):
    raw = name.encode()
    return b"FONT" + len(raw).to_bytes(4, "little") + raw


def word(tmp_path, fonts, keys, start):
    path = tmp_path / "d.adoc"
    path.write_bytes(start)
    (tmp_path / "k").write_bytes(keys.encode())
    env = dict(os.environ, SEMFICE_FONT_DIR=str(fonts))
    done = subprocess.run([EXE, "--script", str(tmp_path / "k"), str(path)], env=env, timeout=60)
    assert done.returncode == 0
    return path.read_bytes()


@pytest.fixture
def fonts(tmp_path):
    folder = tmp_path / "fonts"
    folder.mkdir()
    make_fonts(folder)
    return folder


def test_choosing_a_family_is_saved_with_the_document(tmp_path, fonts, ribbon):  # noqa: F811
    plain = build(TEXT, [(TEXT, 0)])
    # sorted: Cấm Nhúng, Noto Serif, Thử Nghiệm
    assert word(tmp_path, fonts, ribbon(FONT_BUTTON) + row(2), plain) == plain + tail("Noto Serif")
    chosen = word(tmp_path, fonts, ribbon(FONT_BUTTON) + row(3), plain)
    assert chosen == plain + tail("Thử Nghiệm")
    assert word(tmp_path, fonts, "", chosen) == chosen
    assert word(tmp_path, fonts, ribbon(FONT_BUTTON) + row(0), chosen) == plain
    assert word(tmp_path, fonts, ribbon(FONT_BUTTON) + click(600, 8), chosen) == chosen    # closed


def picture(tmp_path, fonts, data):
    path = tmp_path / "p.adoc"
    path.write_bytes(data)
    env = dict(os.environ, SEMFICE_FONT_DIR=str(fonts))
    subprocess.run([EXE, "render", str(path), str(tmp_path / "p.bmp")], env=env, check=True, timeout=60)
    return (tmp_path / "p.bmp").read_bytes()


def test_the_screen_uses_the_family(tmp_path, fonts):
    plain = build(TEXT, [(TEXT, 0)])
    serif = picture(tmp_path, fonts, plain + tail("Noto Serif"))
    built_in = picture(tmp_path, fonts, plain)
    assert serif != built_in
    ribbon_end = 54 + 800 * 4 * 80
    assert serif[:ribbon_end] == built_in[:ribbon_end]     # the interface keeps its font
    status = 54 + 800 * 4 * 576
    assert serif[status:] == built_in[status:]

    # a family this computer does not have: the built in font, and a note
    missing = picture(tmp_path, fonts, plain + tail("Không Có"))
    top = 54 + 800 * 4 * 300
    assert missing[54:top] == picture(tmp_path, fonts, plain)[54:top]


def pdf_fonts(tmp_path, fonts, data):
    pypdf = pytest.importorskip("pypdf")
    path = tmp_path / "e.adoc"
    path.write_bytes(data)
    env = dict(os.environ, SEMFICE_FONT_DIR=str(fonts))
    subprocess.run([EXE, "export", str(path), str(tmp_path / "e.pdf")], env=env, check=True, timeout=60)
    page = pypdf.PdfReader(str(tmp_path / "e.pdf"), strict=True).pages[0]
    assert page.extract_text().split() == TEXT.split()
    return sorted(f.get_object()["/BaseFont"] for f in page["/Resources"]["/Font"].values())


def test_the_pdf_embeds_it_only_when_allowed(tmp_path, fonts):
    plain = build(TEXT, [(TEXT, 0)])
    assert pdf_fonts(tmp_path, fonts, plain) == ["/SEMFIC+NotoSans"]
    assert pdf_fonts(tmp_path, fonts, plain + tail("Noto Serif")) == ["/SEMFIC+NotoSerif"]
    assert pdf_fonts(tmp_path, fonts, plain + tail("Thử Nghiệm")) == ["/SEMFIC+ThuNghiem"]
    assert pdf_fonts(tmp_path, fonts, plain + tail("Cấm Nhúng")) == ["/SEMFIC+NotoSans"]


def test_damaged_font_blocks_are_refused(tmp_path):
    path = tmp_path / "x.adoc"
    plain = build("x", [("x", 0)])
    for bad in (b"FONT" + (0).to_bytes(4, "little"), b"FONT" + (64).to_bytes(4, "little") + b"a" * 64,
                b"FONT" + (9).to_bytes(4, "little") + b"short", b"ABCD" + bytes(4)):
        path.write_bytes(plain + bad)
        done = subprocess.run([EXE, "read", str(path)], capture_output=True)
        assert done.returncode != 0, bad
    both = plain + b"PAGE" + (1).to_bytes(4, "little") + tail("Noto Serif")
    path.write_bytes(both)
    assert subprocess.run([EXE, "read", str(path)], capture_output=True).stdout == b"x"


def test_the_list_is_drawn(tmp_path, fonts):
    path = tmp_path / "m.adoc"
    path.write_bytes(build(TEXT, [(TEXT, 0)]))
    env = dict(os.environ, SEMFICE_FONT_DIR=str(fonts))
    shots = []
    for options in ((), ("--fonts",)):
        subprocess.run([EXE, "render", str(path), str(tmp_path / "m.bmp"), *options], env=env, check=True, timeout=60)
        shots.append((tmp_path / "m.bmp").read_bytes())
    row = lambda data, y: data[54 + (y * 800 + 200) * 4:54 + (y * 800 + 520) * 4]
    # four rows of 22 pixels appear below the ribbon, with a border under them
    assert any(row(shots[0], y) != row(shots[1], y) for y in range(86, 100))      # the first name
    assert row(shots[0], 176) != row(shots[1], 176)
    assert all(row(shots[0], y) == row(shots[1], y) for y in range(180, 300))


def test_an_opentype_cff_family(tmp_path):
    """.otf with CFF outlines: listed, drawn, and embedded whole in the PDF."""
    pypdf = pytest.importorskip("pypdf")
    from test_cff import noto_as_cff
    folder = tmp_path / "fonts"
    folder.mkdir()
    data = noto_as_cff("Chữ CFF", extra=TEXT)
    (folder / "chu.OTF").write_bytes(data)
    assert scan(folder) == [("Chữ CFF", "yes", ["chu.OTF"] * 4)]

    plain = build(TEXT, [(TEXT, 0)])
    chosen = plain + tail("Chữ CFF")
    assert picture(tmp_path, folder, chosen) != picture(tmp_path, folder, plain)
    assert pdf_fonts(tmp_path, folder, chosen) == ["/ThuCFF"]
    page = pypdf.PdfReader(str(tmp_path / "e.pdf"), strict=True).pages[0]
    outer = next(iter(page["/Resources"]["/Font"].values())).get_object()
    inner = outer["/DescendantFonts"][0].get_object()
    assert inner["/Subtype"] == "/CIDFontType0" and "/CIDToGIDMap" not in inner
    embedded = inner["/FontDescriptor"]["/FontFile3"]
    assert embedded["/Subtype"] == "/OpenType" and embedded.get_data() == data
