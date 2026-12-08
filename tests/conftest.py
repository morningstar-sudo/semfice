import ctypes
import os
import subprocess
import sys
import tempfile

import pytest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = "win64" if os.name == "nt" else "linux"
OUT = os.path.join(ROOT, "out", TARGET)


# the applications must not read (or change) the settings of whoever runs this
os.environ["SEMFICE_CONFIG_DIR"] = tempfile.mkdtemp(prefix="semfice-config-")


def pytest_sessionstart(session):
    subprocess.run([sys.executable, os.path.join(ROOT, "build", "build.py"), TARGET], check=True)


@pytest.fixture(scope="session")
def lib():
    name = "core.dll" if os.name == "nt" else "libcore.so"
    dll = ctypes.CDLL(os.path.join(OUT, name))
    ptr, size, u32 = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint32

    def sig(fn, res, *args):
        f = getattr(dll, fn)
        f.restype, f.argtypes = res, list(args)

    sig("of_heap_alloc", ptr, size)
    sig("of_heap_free", None, ptr)
    sig("of_heap_realloc", ptr, ptr, size)
    sig("of_arena_new", ptr, size)
    sig("of_arena_alloc", ptr, ptr, size)
    sig("of_arena_reset", None, ptr)
    sig("of_arena_destroy", None, ptr)
    sig("of_utf8_encode", ctypes.c_int, u32, ptr)
    sig("of_utf8_decode", ctypes.c_int, ptr, size, ctypes.POINTER(u32))
    sig("of_utf8_count", ctypes.c_int64, ptr, size)
    return dll
