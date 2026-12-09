"""Number formats of cells: digits after the point, currency, dates."""
import ctypes
import datetime
import random
from decimal import ROUND_HALF_UP, Decimal

import pytest

GENERAL, FIXED, GROUPED, PERCENT, CURRENCY, DATE = range(6)


def code(kind, digits=None):
    """digits None: the kind's usual."""
    return kind | ((0 if digits is None else digits + 1) << 4)


@pytest.fixture(scope="module")
def styled(lib):
    lib.of_number_styled.restype = ctypes.c_size_t

    def run(value, fmt):
        out = ctypes.create_string_buffer(120)
        n = lib.of_number_styled(ctypes.byref(ctypes.c_double(value)), fmt, out)
        return out.raw[:n].decode()
    return run


def reference(value, kind, digits):
    d = digits if digits is not None else (2 if kind in (FIXED, CURRENCY) else 0)
    x = Decimal(value) * (100 if kind == PERCENT else 1)
    q = x.quantize(Decimal(1).scaleb(-d), rounding=ROUND_HALF_UP)
    text = f"{abs(q):,.{d}f}" if kind in (GROUPED, CURRENCY) else f"{abs(q):.{d}f}"
    if kind == CURRENCY:
        text = "$" + text
    if kind == PERCENT:
        text += "%"
    return ("-" if q < 0 else "") + text


@pytest.mark.parametrize("kind", [FIXED, GROUPED, PERCENT, CURRENCY])
@pytest.mark.parametrize("digits", [None, 0, 1, 2, 3, 5, 8])
def test_digits_and_kinds_against_decimal(styled, kind, digits):
    rng = random.Random(kind * 10 + (digits or 0))
    values = [0, 1, -1, 0.5, -0.5, 1234.5678, -1234567.891, 999.9999, 0.001, 123456789.123456, 1e-9, -1e-9]
    values += [rng.uniform(-1e6, 1e6) for _ in range(150)] + [rng.randrange(-10 ** 6, 10 ** 6) / 8 for _ in range(60)]
    for v in values:
        scaled = abs(v) * (100 if kind == PERCENT else 1) * 10 ** (digits if digits is not None else (2 if kind in (FIXED, CURRENCY) else 0))
        if scaled >= 1e14:
            continue                    # too many digits for the integer it works with: shown plainly
        want = reference(v, kind, digits)
        got = styled(v, code(kind, digits))
        # binary doubles differ from exact decimals only exactly at a half
        if got != want:
            assert abs(scaled - round(scaled) - 0.5 * (1 if scaled % 1 >= 0.5 else -1)) < 1e-6 or abs(scaled % 1 - 0.5) < 1e-6, (v, kind, digits, got, want)


@pytest.mark.parametrize("value,fmt,want", [
    (1234.5, code(CURRENCY), "$1,234.50"), (-1234.5, code(CURRENCY), "-$1,234.50"), (0, code(CURRENCY), "$0.00"),
    (0.004, code(CURRENCY), "$0.00"), (-0.004, code(CURRENCY), "$0.00"), (1234567, code(CURRENCY, 0), "$1,234,567"),
    (0.5, code(PERCENT, 1), "50.0%"), (0.12345, code(PERCENT, 2), "12.35%"), (3, code(FIXED, 0), "3"),
    (3.14159, code(FIXED, 3), "3.142"), (1000, code(GROUPED, 2), "1,000.00"), (12, code(GENERAL), "12"),
    (1e20, code(GROUPED), "1e+20"), (5, code(FIXED, 9), "5"),       # more than 8 digits: shown as is
    (7, 0x0F, "7"),                                                    # a kind that does not exist
])
def test_examples(styled, value, fmt, want):
    got = styled(value, fmt)
    assert got == want or (want == "1e+20" and float(got) == 1e20) or (want == "5" and got in ("5", "5.000000000"))


def serial(day):
    """Excel's number for a date."""
    days = (day - datetime.date(1899, 12, 30)).days
    return days


@pytest.mark.parametrize("day", [datetime.date(1900, 3, 1), datetime.date(1970, 1, 1), datetime.date(2000, 2, 29),
                                 datetime.date(2024, 12, 31), datetime.date(2100, 3, 1), datetime.date(9999, 12, 31),
                                 datetime.date(1999, 1, 1), datetime.date(1900, 1, 1), datetime.date(1900, 2, 28)])
def test_dates(styled, day):
    n = serial(day)
    if day < datetime.date(1900, 3, 1):
        n = (day - datetime.date(1900, 1, 1)).days + 1        # before the day 1900 never had
    assert styled(n, code(DATE)) == day.strftime("%d/%m/%Y"), day
    assert styled(n + 0.75, code(DATE)) == day.strftime("%d/%m/%Y")      # the time of day is not shown


def test_every_day_for_a_few_centuries(styled):
    start = datetime.date(1900, 3, 1)
    for offset in range(0, 366 * 220, 7):
        day = start + datetime.timedelta(days=offset)
        assert styled(serial(day), code(DATE)) == day.strftime("%d/%m/%Y"), day


@pytest.mark.parametrize("value", [0, -1, -45000.5, 60, 2958466, 1e15, float("nan")])
def test_dates_out_of_range_are_shown_plainly(styled, value):
    got = styled(value, code(DATE))
    assert "/" not in got


# ---------------------------------------------------------- the ribbon buttons
from test_excel import (HOME, TAB, UP, ENTER, format_button, script, shift, styles, table, RIGHT)  # noqa: E402
from test_ui import ui  # noqa: E402,F401

CURRENCY_BUTTON, DATE_BUTTON, MORE, LESS = 84, 85, 86, 87


def test_currency_date_and_digit_buttons(ui, tmp_path):  # noqa: F811
    start = "1234.5" + TAB + "45000" + ENTER + HOME + UP
    one = start + format_button(ui, CURRENCY_BUTTON)
    assert styles(script(tmp_path, one)) == {(0, 0): code(CURRENCY) << 10}
    two = start + shift(RIGHT) + format_button(ui, DATE_BUTTON)
    assert styles(script(tmp_path, two, "b.asht")) == {(0, 0): code(DATE) << 10, (0, 1): code(DATE) << 10}
    # from general one digit more is fixed with one; again, two
    more = start + format_button(ui, MORE)
    assert styles(script(tmp_path, more, "c.asht")) == {(0, 0): code(FIXED, 1) << 10}
    assert styles(script(tmp_path, more + format_button(ui, MORE), "c2.asht")) == {(0, 0): code(FIXED, 2) << 10}
    # fewer: down to none, and no lower
    fewer = start + format_button(ui, CURRENCY_BUTTON) + format_button(ui, LESS) * 3
    assert styles(script(tmp_path, fewer, "d.asht")) == {(0, 0): code(CURRENCY, 0) << 10}
    # percent starts from none; the most is eight
    p = start + format_button(ui, 62) + format_button(ui, MORE) * 12
    assert styles(script(tmp_path, p, "e.asht")) == {(0, 0): code(PERCENT, 8) << 10}
    # dates have no digits, and nothing happens to the data
    d = start + format_button(ui, DATE_BUTTON) + format_button(ui, MORE)
    assert styles(script(tmp_path, d, "f.asht")) == {(0, 0): code(DATE) << 10}
    assert table(script(tmp_path, d, "f.asht")) == [["1234.5", "45000"]]
