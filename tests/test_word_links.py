"""Web addresses in Word: underlined, and Ctrl+click opens them."""
import os
import subprocess

from conftest import OUT
from test_format import build
from test_word import RIBBON

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
CTRL_CLICK = "\x1a"


def ctrl_click(x, y):
    return CTRL_CLICK + chr(x // 8) + chr((y + RIBBON) // 4)


def run_with_log(tmp_path, text, keys, name="l.docf"):
    doc = tmp_path / name
    doc.write_bytes(build(text, [(text, 0)]))
    log = tmp_path / "opened.txt"
    if log.exists():
        log.unlink()
    (tmp_path / "keys").write_bytes(keys.encode())
    env = dict(os.environ, SEMFICE_URL_TEST=str(log))
    subprocess.run([EXE, "--script", str(tmp_path / "keys"), str(doc)], check=True, timeout=30, env=env)
    return log.read_text() if log.exists() else None


def test_ctrl_click_opens_the_address_under_the_pointer(tmp_path):
    text = "see https://example.com/page now\n"
    # the line is at the top of the area under the ribbon; "see " is about 30 pixels wide, the address 200
    assert run_with_log(tmp_path, text, ctrl_click(120, 10)) == "https://example.com/page"
    assert run_with_log(tmp_path, text, ctrl_click(40, 10)) is None            # on "see": only a click
    assert run_with_log(tmp_path, text, "\x1d" + chr(120 // 8) + chr((10 + RIBBON) // 4)) is None   # no Ctrl


def test_punctuation_and_brackets_are_not_part_of_the_address(tmp_path):
    text = "(read http://a.example/x?y=1, then stop.)\n"
    assert run_with_log(tmp_path, text, ctrl_click(130, 10)) == "http://a.example/x?y=1"


def test_only_web_addresses_are_opened(tmp_path):
    for text in ("file:///etc/passwd and ftp://x.example/y\n", "javascript:alert(1) http:/x\n", "https:// alone\n"):
        for x in (60, 120, 200):
            assert run_with_log(tmp_path, text, ctrl_click(x, 16)) is None


def test_the_address_is_underlined_in_blue(tmp_path):
    plain = tmp_path / "p.docf"
    linked = tmp_path / "k.docf"
    for path, text in ((plain, "see the page now\n"), (linked, "see https://example.com/page now\n")):
        path.write_bytes(build(text, [(text, 0)]))
        subprocess.run([EXE, "render", str(path), str(tmp_path / (path.stem + ".bmp"))], check=True, timeout=30)
    blue = bytes([0xC1, 0x63, 0x05])
    assert (tmp_path / "k.bmp").read_bytes()[54:].count(blue) > 100
    assert (tmp_path / "p.bmp").read_bytes()[54:].count(blue) == 0
