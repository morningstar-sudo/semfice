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
    for name in ("word.exe", "slides.exe", "demo.exe"):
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


@needs_display
@pytest.mark.parametrize("mode", ["selftest", "selftest-noshm"])
def test_window_shows_what_was_drawn(mode, tmp_path):
    p = subprocess.run([EXE, mode], cwd=tmp_path, timeout=30)
    assert p.returncode == 0, list(tmp_path.glob("crash-*.log"))
