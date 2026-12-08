import ctypes
import unicodedata

import pytest

TELEX, VNI = 1, 2


@pytest.fixture
def compose(lib):
    lib.of_ime_compose.restype = ctypes.c_size_t
    lib.of_ime_compose.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_void_p]

    def run(keys, method=TELEX):
        raw = keys.encode()
        out = ctypes.create_string_buffer(4 * len(raw) + 4)
        n = lib.of_ime_compose(raw, len(raw), method, out)
        return out.raw[:n].decode()

    return run


TELEX_WORDS = """
tieengs tiếng  Vieetj Việt  dduwowngf đường  Ddoocj Độc  DDAANF ĐẦN
hoaf hòa  thuyr thủy  khoer khỏe  quar quả  quys quý  gias giá  gif gì
nghieeng nghiêng  nguyeenx nguyễn  khuyru khuỷu  ngoaif ngoài  toans toán
muaw mưa  muwa mưa  ruwowuj rượu  uow ươ  nguowif người  hoawcj hoặc
trawng trăng  mow mơ  tuw tư  w ư  Nhw Như  chaof chào  banj bạn
sos só  xin xin  xong xong  ans án  anhs ánh  yeeu yêu  ieef iề
tieecj tiệc  dod đo  hocj học  vietej việt  ass as  aaa aa  eee ee
ooo oo  ddd dd  ww w  asz a  azz azz  tex tẽ  arr ar  uww uw  aww aw
"""
VNI_WORDS = """
tie6ng1 tiếng  Vie6t5 Việt  d9u7o7ng2 đường  d9uong72 đường  hoa2 hòa
qua3 quả  tra8ng trăng  nguoi72 người  mu7a mưa  a11 a1
a66 a6  d99 d9  a10 a  abc123 ảbc  bc123 bc123
"""


def pairs(text):
    words = text.split()
    return list(zip(words[::2], words[1::2]))


@pytest.mark.parametrize("keys,want", pairs(TELEX_WORDS))
def test_telex(compose, keys, want):
    assert compose(keys) == want


@pytest.mark.parametrize("keys,want", pairs(VNI_WORDS))
def test_vni(compose, keys, want):
    assert compose(keys, VNI) == want


def test_every_vowel_and_tone_is_precomposed(compose):
    forms = {"a": "a", "aw": "ă", "aa": "â", "e": "e", "ee": "ê", "i": "i",
             "o": "o", "oo": "ô", "ow": "ơ", "u": "u", "uw": "ư", "y": "y"}
    marks = {"": "", "s": "\u0301", "f": "\u0300", "r": "\u0309", "x": "\u0303", "j": "\u0323"}
    for keys, base in forms.items():
        for key, mark in marks.items():
            want = unicodedata.normalize("NFC", base + mark)
            assert compose(keys + key) == want
            assert compose((keys + key).upper()) == want.upper()


def test_off_passes_keys_through(compose):
    assert compose("Tieengs", 0) == "Tieengs"


def test_long_input_is_bounded(compose):
    assert compose("a" * 100, 0) == "a" * 32
    compose("aswdj" * 20)
