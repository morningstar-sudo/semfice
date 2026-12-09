"""Typing stays quick in long documents, and the word count is right."""
import os
import random
import re
import subprocess

import pytest

from conftest import OUT

EXE = os.path.join(OUT, "word.exe" if os.name == "nt" else "word")


def word(*args):
    done = subprocess.run([EXE, *map(str, args)], capture_output=True, check=True, timeout=120)
    return done.stdout.decode()


def count(data):
    return len([w for w in re.split(rb"[\x00-\x20]+", data) if w])


@pytest.mark.parametrize("seed", range(4))
def test_word_count_matches_python(tmp_path, seed):
    rng = random.Random(seed)
    pieces = ["a", "từ", "👍", " ", " ", "\n", "\t", "x" * 17, " " * 20, "!", ""]
    path = tmp_path / "w.txt"
    # lengths around the 16 byte steps and the 255 step flush of the counter
    for size in [0, 1, 2, 15, 16, 17, 18, 31, 33, 100, 5000, 9000]:
        text = "".join(rng.choice(pieces) for _ in range(size)).encode()
        path.write_bytes(text)
        assert int(word("words", path)) == count(text), (seed, size)


def test_a_long_run_of_one_letter_words(tmp_path):
    path = tmp_path / "m.txt"
    path.write_bytes(b"a " * 100000)          # every counter lane is busy
    assert int(word("words", path)) == 100000


def test_typing_in_a_document_of_well_over_100_pages(tmp_path):
    rng = random.Random(1)
    words = "một hai ba bốn năm sáu bảy tám chín mười tài liệu dài để đo tốc độ gõ phím".split()
    path = tmp_path / "long.txt"
    path.write_text("\n".join(" ".join(rng.choice(words) for _ in range(60)) for _ in range(2400)),
                    encoding="utf-8", newline="\n")
    microseconds = int(word("bench", path).split()[0])
    print(f"\n{microseconds} us per key")
    # 2 ms is the goal on a desktop (about 1.4 ms there); shared CI machines
    # are slower, so this only catches a real regression
    assert microseconds < 8000
