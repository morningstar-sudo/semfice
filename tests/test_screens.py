"""Whole windows of the three programs, identical on every operating system.

After an intended change of appearance, regenerate with SEMFICE_UPDATE_GOLDEN=1
and look at the pictures before committing them.
"""
import os
import subprocess
import zlib

import pytest

from conftest import OUT
from test_slides import RECT, TEXT, build

GOLDEN = os.path.join(os.path.dirname(__file__), "golden")


def program(name):
    return os.path.join(OUT, name + (".exe" if os.name == "nt" else ""))


def excel(tmp_path):
    (tmp_path / "t.csv").write_text("Tên,Số lượng,Giá\nBút,3,5000\nVở,10,12000\n", encoding="utf-8")
    return ["excel", "render", str(tmp_path / "t.csv"), str(tmp_path / "o.bmp")]


def slides(tmp_path):
    (tmp_path / "d.pptf").write_bytes(build([[
        dict(type=TEXT, x=60, y=40, w=700, h=90, colour=0, text="Đề cương quý 1"),
        dict(type=RECT, x=80, y=200, w=220, h=130, text="Bắt đầu")], []]))
    return ["slides", "render", str(tmp_path / "d.pptf"), str(tmp_path / "o.bmp"), "--window"]


@pytest.mark.parametrize("make", [excel, slides])
def test_window_golden(tmp_path, make):
    name, *args = make(tmp_path)
    subprocess.run([program(name), *args], check=True, timeout=60)
    got = (tmp_path / "o.bmp").read_bytes()
    golden = os.path.join(GOLDEN, name + "_window.bmp.z")
    if os.environ.get("SEMFICE_UPDATE_GOLDEN"):
        with open(golden, "wb") as fh:
            fh.write(zlib.compress(got, 9))
    with open(golden, "rb") as fh:
        want = zlib.decompress(fh.read())
    different = sum(a != b for a, b in zip(got, want))
    assert len(got) == len(want) and different == 0, f"{different} bytes differ"
