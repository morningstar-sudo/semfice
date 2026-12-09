import os
import subprocess

import pytest

from conftest import OUT

EXE = os.path.join(OUT, "demo.exe" if os.name == "nt" else "demo")
needs_display = pytest.mark.skipif(
    os.name != "nt" and not os.environ.get("DISPLAY"), reason="no X display")


@pytest.mark.skipif(os.name != "nt", reason="Windows window styles")
def test_applications_do_not_stay_on_top_of_other_windows(tmp_path):
    import ctypes
    import time
    from ctypes import wintypes

    user32 = ctypes.WinDLL("user32")
    user32.GetWindowLongPtrW.restype = ctypes.c_ssize_t
    user32.GetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int]
    enum_proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    for name in ("word.exe", "excel.exe", "slides.exe", "demo.exe"):
        app = subprocess.Popen([os.path.join(OUT, name)], cwd=tmp_path)
        try:
            found = []

            def visit(hwnd, _):
                pid = wintypes.DWORD()
                user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
                cls = ctypes.create_unicode_buffer(64)
                user32.GetClassNameW(hwnd, cls, 64)
                if pid.value == app.pid and cls.value == "semfice":
                    found.append(hwnd)
                return True

            for _ in range(100):
                user32.EnumWindows(enum_proc(visit), 0)
                if found:
                    break
                time.sleep(0.05)
            assert found, name
            time.sleep(0.2)
            ex_style = user32.GetWindowLongPtrW(found[0], -20)       # GWL_EXSTYLE
            assert not ex_style & 0x8, f"{name} is always on top"    # WS_EX_TOPMOST
        finally:
            app.kill()
            app.wait()


@pytest.mark.skipif(os.name != "nt", reason="the system file chooser is used on Windows only")
def test_windows_uses_the_system_file_dialog(tmp_path, lib):
    """Press Save as on the ribbon, find the system dialog, accept it."""
    import ctypes
    import time
    from ctypes import wintypes

    from conftest import ROOT

    user32 = ctypes.WinDLL("user32")
    user32.PostMessageW.argtypes = [wintypes.HWND, ctypes.c_uint, wintypes.WPARAM, wintypes.LPARAM]
    enum_proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    # where the File tab and the Save as button are
    with open(os.path.join(ROOT, "assets", "fonts", "NotoSans-Regular.ttf"), "rb") as fh:
        font = fh.read()
    buf = ctypes.create_string_buffer(font, len(font))
    lib.of_text_set_font.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    lib.of_text_set_font(buf, len(font))
    lib.of_ui_ribbon.argtypes = [ctypes.c_void_p] + [ctypes.c_int] * 3

    def centre(code, tab):
        lib.of_ui_set_tab(tab)
        hits = [(x, y) for y in range(2, 80, 4) for x in range(0, 800, 2)
                if lib.of_ui_ribbon(None, 800, x, y) == code]
        lib.of_ui_set_tab(0)
        xs, ys = [h[0] for h in hits], [h[1] for h in hits]
        return (min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2

    from test_ui import entry                   # here: test_ui imports this module
    file_tab, save_as = centre(0x101, 0), entry(19)
    lib.of_text_set_font(None, 0)

    target = tmp_path / "tài liệu mới.txt"          # does not exist yet
    app = subprocess.Popen([os.path.join(OUT, "word.exe"), str(target)], cwd=tmp_path)

    def windows(class_name):
        found = []

        def visit(hwnd, _):
            pid = wintypes.DWORD()
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            name = ctypes.create_unicode_buffer(64)
            user32.GetClassNameW(hwnd, name, 64)
            if pid.value == app.pid and name.value == class_name and user32.IsWindowVisible(hwnd):
                found.append(hwnd)
            return True

        user32.EnumWindows(enum_proc(visit), 0)
        return found

    def wait_for(what, seconds=15):
        end = time.time() + seconds
        while time.time() < end:
            result = what()
            if result:
                return result
            time.sleep(0.1)
        raise AssertionError("timed out")

    try:
        main = wait_for(lambda: windows("semfice"))[0]
        time.sleep(0.5)
        for x, y in (file_tab, save_as):
            user32.PostMessageW(main, 0x0201, 1, (y << 16) | x)
            user32.PostMessageW(main, 0x0202, 0, (y << 16) | x)
            time.sleep(0.4)
        dialog = wait_for(lambda: windows("#32770"))[0]
        time.sleep(1.0)
        user32.GetDlgItem.restype = wintypes.HWND
        button = user32.GetDlgItem(wintypes.HWND(dialog), 1)   # IDOK
        # the new-style dialog treats the command as Cancel without the button
        user32.PostMessageW(dialog, 0x0111, 1, button)          # WM_COMMAND
        wait_for(target.exists)
        assert not windows("#32770")
    finally:
        app.kill()
        app.wait()
    assert not list(tmp_path.glob("crash-*.log"))


@needs_display
def test_caret_blinks(tmp_path):
    exe = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")
    p = subprocess.run([exe, "--blinktest"], cwd=tmp_path, timeout=30)
    assert p.returncode == 0                 # it was seen both on and off


@needs_display
@pytest.mark.parametrize("mode", ["selftest", "selftest-noshm"])
def test_window_shows_what_was_drawn(mode, tmp_path):
    p = subprocess.run([EXE, mode], cwd=tmp_path, timeout=30)
    assert p.returncode == 0, list(tmp_path.glob("crash-*.log"))


@pytest.mark.skipif(os.name != "nt", reason="drives the window with Win32 messages")
def test_excel_window_types_asks_and_saves(tmp_path):
    import ctypes
    import time
    from ctypes import wintypes

    user32 = ctypes.WinDLL("user32")
    user32.PostMessageW.argtypes = [wintypes.HWND, ctypes.c_uint, wintypes.WPARAM, wintypes.LPARAM]
    enum_proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    excel = os.path.join(OUT, "excel.exe")
    path = tmp_path / "w.asht"
    app = subprocess.Popen([excel, str(path)], cwd=tmp_path)
    try:
        found = []

        def visit(hwnd, _):
            pid = wintypes.DWORD()
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            if pid.value == app.pid and user32.IsWindowVisible(hwnd):
                found.append(hwnd)
            return True

        for _ in range(100):
            user32.EnumWindows(enum_proc(visit), 0)
            if found:
                break
            time.sleep(0.05)
        assert found
        window = found[0]
        for char in "=6*7":
            user32.PostMessageW(window, 0x0102, ord(char), 0)       # WM_CHAR
        user32.PostMessageW(window, 0x0100, 0x0D, 0)                # Enter
        time.sleep(0.2)
        user32.PostMessageW(window, 0x0010, 0, 0)                   # WM_CLOSE
        time.sleep(0.3)
        assert app.poll() is None, "closed without asking to save"
        user32.PostMessageW(window, 0x0100, 0x0D, 0)                # Save
        assert app.wait(timeout=10) == 0
    finally:
        if app.poll() is None:
            app.kill()
            app.wait()
    shown = subprocess.run([excel, "query", str(path)], capture_output=True, check=True).stdout
    assert shown == b"42\n"
