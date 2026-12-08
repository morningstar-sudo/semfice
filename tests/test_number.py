import ctypes
import math
import random
import struct

import pytest


@pytest.fixture
def numbers(lib):
    d = ctypes.POINTER(ctypes.c_double)
    lib.of_number_parse.argtypes = [ctypes.c_char_p, ctypes.c_size_t, d]
    lib.of_number_format.argtypes = [d, ctypes.c_void_p]
    lib.of_number_format.restype = ctypes.c_size_t

    def parse(text):
        out = ctypes.c_double()
        raw = text.encode()
        return out.value if lib.of_number_parse(raw, len(raw), ctypes.byref(out)) else None

    def show(value):
        buf = ctypes.create_string_buffer(48)
        n = lib.of_number_format(ctypes.byref(ctypes.c_double(value)), buf)
        return buf.raw[:n].decode()

    return parse, show


def test_parse(numbers):
    parse, _ = numbers
    for text in ["0", "-0", "42", "+7", "3.14", "-2.5e10", "1E-5", ".5", "5.", "123456789012345",
                 "0.1", "1e22", "1e-22", "99999999999999999999"]:
        assert parse(text) == float(text), text
    assert parse("50%") == 0.5 and parse("-2.5%") == -0.025
    # far outside 10**±22 the last bit or so may differ
    assert math.isclose(parse("1.797693134862e308"), 1.797693134862e308, rel_tol=1e-14)
    assert math.isclose(parse("4.5e-300"), 4.5e-300, rel_tol=1e-14)
    for bad in ["", "-", ".", "e5", "1e", "1e+", "12a", "1 2", "--1", "1.2.3", "%", "5%%", "1e999", "nan", "inf"]:
        assert parse(bad) is None, bad


def test_parse_is_close_to_python(numbers):
    parse, _ = numbers
    rng = random.Random(1)
    for _ in range(5000):
        text = f"{rng.randrange(-10**9, 10**9)}.{rng.randrange(10**6)}e{rng.randrange(-30, 30)}"
        assert math.isclose(parse(text), float(text), rel_tol=3e-16), text


def test_format(numbers):
    _, show = numbers
    for value, want in [(0, "0"), (-0.0, "0"), (1, "1"), (-1, "-1"), (10, "10"), (1.5, "1.5"),
                        (0.1 + 0.2, "0.3"), (1 / 3, "0.333333333333333"), (100.0, "100"),
                        (123456789012345.0, "123456789012345"), (1e15, "1E+15"), (-2.5e-12, "-2.5E-12"),
                        (0.000125, "0.000125"), (1e-9, "0.000000001"), (999999999999999.9, "1E+15"),
                        (float("inf"), "#NUM!"), (float("nan"), "#NUM!")]:
        assert show(value) == want, value


def test_format_keeps_15_digits(numbers):
    _, show = numbers
    rng = random.Random(2)
    for _ in range(5000):
        value = struct.unpack("<d", struct.pack("<Q", rng.getrandbits(64)))[0]
        if not math.isfinite(value) or not 1e-250 < abs(value) < 1e250:
            continue
        assert math.isclose(float(show(value)), value, rel_tol=6e-15), (value, show(value))
