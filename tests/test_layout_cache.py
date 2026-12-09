"""The paragraph line cache must behave exactly like laying out from scratch."""
import random
import time

import pytest

from test_format import build, parse
from test_word import END, HOME, UP, DOWN, LEFT, RIGHT, ENTER, BACK, DEL, ctrl, run, shift

TOP = "\x13" + HOME                      # Ctrl+Home
MOVES = [LEFT, RIGHT, UP, DOWN, HOME, END]
EDITS = ["a", "từ ", "dài-dài ", ", ", ENTER, BACK, DEL, ctrl("z"), ctrl("y"),
         shift(RIGHT) * 4 + ctrl("b"), shift(END) + ctrl("g"), ctrl("m"), ctrl("j"), ctrl("k"),
         ctrl("a") + ctrl("l"), shift(DOWN) + ctrl("x"), ctrl("v"), shift(DOWN) + ctrl("c")]


def start_document(rng):
    runs = []
    for _ in range(30):
        words = " ".join(rng.choice(["một", "hai", "ba-bốn", "x", "mươi,"]) for _ in range(rng.randrange(0, 40)))
        runs.append((words + "\n", rng.choice([0, 0, 1, 1 << 3, 3 << 6, 1 << 11, 2 << 13])))
    if rng.random() < 0.5:                    # identical paragraphs share a cache entry
        runs += [runs[0]] * 3
    return build("".join(t for t, _ in runs), runs)


@pytest.mark.parametrize("seed", range(20))
def test_cached_layout_matches_a_fresh_one(tmp_path, seed):
    rng = random.Random(seed)
    base = start_document(rng)
    edits = "".join(rng.choice(EDITS + MOVES * 3) for _ in range(60))
    probe = "".join(rng.choice(MOVES + [DOWN] * 4) for _ in range(40)) + "|"
    code, saved = run(tmp_path, edits, base, name="a.docf")
    assert code == 0
    # one process edits, then walks around with a warm cache ...
    code, warm = run(tmp_path, edits + TOP + probe, base, name="warm.docf")
    assert code == 0
    # ... another loads the saved result and walks the same way from nothing
    code, cold = run(tmp_path, TOP + probe, saved, name="cold.docf")
    assert code == 0
    assert parse(warm) == parse(cold)


def test_layout_of_a_long_document_is_not_redone_for_every_key(tmp_path):
    line = "Đoạn văn tiếng Việt dài vừa phải để phải xuống dòng một lần khi dàn trang ra màn hình.\n"
    body = (line * 3000).encode()
    keys = ("x" + DOWN) * 300                 # every Down needs a layout
    start = time.perf_counter()
    code, _ = run(tmp_path, keys, body)
    elapsed = time.perf_counter() - start
    assert code == 0
    assert elapsed < 8, f"{elapsed:.1f} s for 300 layouts"
