import os
import subprocess

from conftest import OUT

EXE = os.path.join(OUT, "crashtest.exe" if os.name == "nt" else "crashtest")


def run(mode, cwd):
    p = subprocess.run([EXE, mode], cwd=cwd, capture_output=True, text=True, timeout=60)
    ranges = {}
    for line in p.stdout.split("\n"):
        if line.strip():
            name, lo, hi = line.split()
            ranges[name] = (int(lo, 16), int(hi, 16))
    return p.returncode, ranges


def report(cwd):
    logs = list(cwd.glob("crash-*.log"))
    assert len(logs) == 1
    fields, bt = {}, []
    for line in logs[0].read_text().splitlines()[1:]:
        key, value = line.split("=", 1)
        if key == "bt":
            bt.append(int(value, 16))
        else:
            fields[key.strip()] = int(value, 16)
    return fields, bt


def inside(addr, rng):
    return rng[0] < addr <= rng[1]


def test_null_write_in_secondary_thread(tmp_path):
    code, r = run("null", tmp_path)
    assert code == 70
    fields, bt = report(tmp_path)
    assert fields["fault_addr"] == 0
    assert inside(fields["rip"], r["crash_c"])
    assert len(bt) >= 3
    assert inside(bt[0], r["crash_c"])
    assert inside(bt[1], r["crash_b"])
    assert inside(bt[2], r["crash_a"])


def test_stack_overflow_is_reported(tmp_path):
    code, r = run("overflow", tmp_path)
    assert code == 70
    fields, bt = report(tmp_path)
    assert inside(fields["rip"], r["recurse"])
    assert len(bt) > 10
    assert all(inside(a, r["recurse"]) for a in bt[1:10])


def test_64k_frame_does_not_crash(tmp_path):
    code, _ = run("bigframe", tmp_path)
    assert code == 0
    assert not list(tmp_path.glob("crash-*.log"))
