"""Add-ins, step P1: the C interface and turning plugins off."""
import ctypes
import os
import shutil
import subprocess

import pytest

from conftest import OUT, ROOT
from test_rich import ribbon  # noqa: F401
from test_ui import ui  # noqa: F401
from test_word import END, RIGHT, click, ctrl, shift, text

ESC = ""

SUFFIX = ".exe" if os.name == "nt" else ""
APPS = [os.path.join(OUT, name + SUFFIX) for name in ("word", "excel", "slides")]
PDF = os.path.join(OUT, "plugins", "pdf.dll" if os.name == "nt" else "pdf.so")


class HostAPI(ctypes.Structure):
    _fields_ = [("struct_size", ctypes.c_uint32), ("abi_version", ctypes.c_uint32), ("app", ctypes.c_char_p)]


class PluginInfo(ctypes.Structure):
    _fields_ = [("struct_size", ctypes.c_uint32), ("abi_version", ctypes.c_uint32), ("name", ctypes.c_char_p),
                ("version", ctypes.c_char_p), ("api", ctypes.c_void_p)]


P, N = ctypes.c_void_p, ctypes.c_size_t
EXPORT_TEXT = ctypes.CFUNCTYPE(P, ctypes.c_char_p, N, P, P, ctypes.POINTER(N))
FREE = ctypes.CFUNCTYPE(None, P)


class PdfApi(ctypes.Structure):
    _fields_ = [("struct_size", ctypes.c_uint32), ("reserved", ctypes.c_uint32), ("export_text", EXPORT_TEXT),
                ("draw", P), ("free", FREE), ("set_page", ctypes.CFUNCTYPE(None, ctypes.c_uint32)),
                ("set_images", ctypes.CFUNCTYPE(None, P, ctypes.c_uint32)),
                ("set_marks", ctypes.CFUNCTYPE(None, P, P))]


def init():
    plugin = ctypes.CDLL(PDF)
    plugin.office_plugin_init.restype = ctypes.POINTER(PluginInfo)
    plugin.office_plugin_init.argtypes = [ctypes.POINTER(HostAPI)]
    return plugin


def test_the_plugin_speaks_the_c_abi():
    plugin = init()
    host = HostAPI(ctypes.sizeof(HostAPI), 1, b"test")
    info = plugin.office_plugin_init(ctypes.byref(host)).contents
    assert (info.struct_size, info.abi_version, info.name) == (ctypes.sizeof(PluginInfo), 1, b"pdf")
    api = ctypes.cast(info.api, ctypes.POINTER(PdfApi)).contents
    assert api.struct_size == ctypes.sizeof(PdfApi)
    assert api.set_images                      # pictures of the host, may be none
    assert api.set_marks                       # the head and foot texts of every page, may be none
    api.set_images(None, 0)
    with open(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"), "rb") as fh:
        font = fh.read()
    keep = ctypes.create_string_buffer(font, len(font))
    faces = (ctypes.c_void_p * 16)(ctypes.addressof(keep), len(font))
    length = N()
    text = "gọi từ C".encode()
    document = api.export_text(text, len(text), faces, None, ctypes.byref(length))
    data = ctypes.string_at(document, length.value)
    assert data.startswith(b"%PDF-") and data.rstrip().endswith(b"%%EOF")
    api.free(document)


@pytest.mark.parametrize("host", [None, HostAPI(4, 1, b"x"), HostAPI(16, 2, b"x")])
def test_an_incompatible_host_is_refused(host):
    info = init().office_plugin_init(None if host is None else ctypes.byref(host))
    assert not info


def plugin(app, *args, config, code=0):
    env = dict(os.environ, SEMFICE_CONFIG_DIR=str(config))
    done = subprocess.run([app, "plugin", *args], capture_output=True, env=env, timeout=30)
    assert done.returncode == code, (args, done.stdout, done.stderr)
    return done.stdout.decode()


def export(config, tmp_path, name="o.pdf"):
    source = tmp_path / "a.txt"
    source.write_text("xuất", encoding="utf-8")
    env = dict(os.environ, SEMFICE_CONFIG_DIR=str(config))
    return subprocess.run([APPS[0], "export", str(source), str(tmp_path / name)], capture_output=True, env=env)


def test_turning_a_plugin_off_and_on(tmp_path):
    config = tmp_path / "cấu hình" / "sâu" / "hơn"          # made when needed
    assert plugin(APPS[0], "list", config=config) == "pdf enabled\ntools enabled\n"
    assert not config.exists()                              # looking creates nothing
    plugin(APPS[0], "disable", "pdf", config=config)
    assert (config / "plugins.cfg").read_bytes() == b"pdf\n"
    for app in APPS:                                        # one setting for the suite
        assert plugin(app, "list", config=config) == "pdf disabled\ntools enabled\n"
    refused = export(config, tmp_path)
    assert refused.returncode == 1 and b"turned off" in refused.stderr
    assert not (tmp_path / "o.pdf").exists()
    plugin(APPS[1], "enable", "pdf", config=config)
    assert (config / "plugins.cfg").read_bytes() == b""
    assert export(config, tmp_path).returncode == 0 and (tmp_path / "o.pdf").exists()


def test_other_apps_respect_the_setting(tmp_path):
    config = tmp_path / "c"
    plugin(APPS[2], "disable", "pdf", config=config)
    env = dict(os.environ, SEMFICE_CONFIG_DIR=str(config))
    (tmp_path / "s.csv").write_text("1\n")
    done = subprocess.run([APPS[1], "export", str(tmp_path / "s.csv"), str(tmp_path / "s.pdf")],
                          capture_output=True, env=env)
    assert done.returncode == 1 and not (tmp_path / "s.pdf").exists()


@pytest.mark.parametrize("args", [(), ("frobnicate",), ("enable",), ("disable", "nope"),
                                  ("enable", "../pdf"), ("install", "x")])
def test_command_errors(tmp_path, args):
    for app in APPS:
        plugin(app, *args, config=tmp_path / "c", code=1)
    assert not (tmp_path / "c").exists()


def test_a_hand_edited_settings_file(tmp_path):
    config = tmp_path / "c"
    config.mkdir()
    for content, state in [(b"pdf\r\n", "disabled"), (b"pdf", "disabled"), (b"other\npdf\n", "disabled"),
                           (b"pdfx\n", "enabled"), (b"pd\n", "enabled"), (b"\n\n", "enabled"), (b"", "enabled")]:
        (config / "plugins.cfg").write_bytes(content)
        assert plugin(APPS[0], "list", config=config) == f"pdf {state}\ntools enabled\n", content


# ------------------------------------------------- step P2: commands in word
ADDINS = 75
OPEN_QUOTE, CLOSE_QUOTE = "\u201c", "\u201d"


def command(row):
    """Click a row of the add-in list."""
    return click(210, 4 + 22 * row + 8)


def test_a_plugin_command_acts_on_the_selection(tmp_path, ribbon):  # noqa: F811
    start = b"xin ch\xc3\xa0o"
    quoted = text(tmp_path, shift(RIGHT) * 3 + ribbon(ADDINS) + command(0), start)
    assert quoted == OPEN_QUOTE + "xin" + CLOSE_QUOTE + " ch\u00e0o"
    assert text(tmp_path, shift(RIGHT) * 3 + ribbon(ADDINS) + command(0) + ctrl("z"), start) == "xin ch\u00e0o"
    assert text(tmp_path, ribbon(ADDINS) + command(0), start) == OPEN_QUOTE + CLOSE_QUOTE + "xin ch\u00e0o"
    ruled = text(tmp_path, END + ribbon(ADDINS) + command(1) + "sau", start)
    assert ruled == "xin ch\u00e0o\n" + "\u2014" * 12 + "\nsau"


def test_closing_the_list_does_nothing(tmp_path, ribbon):  # noqa: F811
    assert text(tmp_path, ribbon(ADDINS) + click(600, 8) + "!", b"a") == "!a"
    assert text(tmp_path, ribbon(ADDINS) + command(7) + "!", b"a") == "!a"
    assert text(tmp_path, ribbon(ADDINS) + ESC + "!", b"a") == "!a"


def test_a_disabled_plugin_offers_nothing(tmp_path, ribbon):  # noqa: F811
    config = tmp_path / "c"
    plugin(APPS[0], "disable", "tools", config=config)
    path = tmp_path / "d.txt"
    path.write_bytes(b"abc")
    (tmp_path / "k").write_bytes((ribbon(ADDINS) + command(0)).encode())
    env = dict(os.environ, SEMFICE_CONFIG_DIR=str(config))
    assert subprocess.run([APPS[0], "--script", str(tmp_path / "k"), str(path)], env=env).returncode == 0
    assert path.read_bytes() == b"abc"


def test_a_missing_plugin_file_is_not_an_error(tmp_path, ribbon):  # noqa: F811
    folder = tmp_path / "install"
    shutil.copytree(os.path.join(OUT, "assets"), folder / "assets")
    shutil.copy(APPS[0], folder / os.path.basename(APPS[0]))
    path = tmp_path / "d.txt"
    path.write_bytes(b"abc")
    (tmp_path / "k").write_bytes((ribbon(ADDINS) + command(0)).encode())
    done = subprocess.run([str(folder / os.path.basename(APPS[0])), "--script", str(tmp_path / "k"), str(path)])
    assert done.returncode == 0 and path.read_bytes() == b"abc"


def test_the_list_is_drawn(tmp_path):
    path = tmp_path / "a.txt"
    path.write_bytes(b"x")
    shots = []
    for options in ((), ("--addins",)):
        subprocess.run([APPS[0], "render", str(path), str(tmp_path / "a.bmp"), *options], check=True)
        shots.append((tmp_path / "a.bmp").read_bytes())
    row = lambda data, y: data[54 + (y * 800 + 200) * 4:54 + (y * 800 + 520) * 4]
    assert any(row(shots[0], y) != row(shots[1], y) for y in range(108, 122))      # the second command
    assert row(shots[0], 132) != row(shots[1], 132)                                # the border below
