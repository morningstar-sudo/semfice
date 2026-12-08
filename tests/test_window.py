import os
import subprocess

import pytest

from conftest import OUT

EXE = os.path.join(OUT, "demo.exe" if os.name == "nt" else "demo")
needs_display = pytest.mark.skipif(
    os.name != "nt" and not os.environ.get("DISPLAY"), reason="no X display")


@needs_display
@pytest.mark.parametrize("mode", ["selftest", "selftest-noshm"])
def test_window_shows_what_was_drawn(mode, tmp_path):
    p = subprocess.run([EXE, mode], cwd=tmp_path, timeout=30)
    assert p.returncode == 0, list(tmp_path.glob("crash-*.log"))
