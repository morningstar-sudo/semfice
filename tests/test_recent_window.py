"""A program with a window notes the file it saves in the recent list."""
import os
import subprocess

from test_word import EXE, needs_display


@needs_display
def test_a_saved_file_is_noted(tmp_path):
    doc = tmp_path / "noted.txt"
    config = os.environ["SEMFICE_CONFIG_DIR"]
    recent = os.path.join(config, "recent.txt")
    if os.path.exists(recent):
        os.remove(recent)
    p = subprocess.run([EXE, "--keytest", str(doc)], cwd=tmp_path, timeout=30)
    assert p.returncode == 0
    lines = open(recent, encoding="utf-8").read().split("\n")
    assert str(doc) in lines


def test_a_script_run_leaves_the_list_alone(tmp_path):
    config = os.environ["SEMFICE_CONFIG_DIR"]
    recent = os.path.join(config, "recent.txt")
    if os.path.exists(recent):
        os.remove(recent)
    (tmp_path / "keys").write_bytes(b"hi")
    subprocess.run([EXE, "--script", str(tmp_path / "keys"), str(tmp_path / "s.txt")], check=True, timeout=30)
    assert not os.path.exists(recent)
