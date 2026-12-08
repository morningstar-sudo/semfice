import ctypes
import random

from test_piece import pt, read  # noqa: F401


def test_random_undo_redo_matches_a_model(pt):  # noqa: F811
    p, i64 = ctypes.c_void_p, ctypes.c_int64
    pt.of_hist_new.restype = p
    pt.of_hist_checkpoint.argtypes = [p, p, i64]
    for name in ("of_hist_undo", "of_hist_redo"):
        getattr(pt, name).restype = i64
        getattr(pt, name).argtypes = [p, p, i64]

    rng = random.Random(11)
    table, hist = pt.of_pt_new(None, 0), pt.of_hist_new()
    text, undo, redo, cursor = b"", [], [], 0
    for step in range(4000):
        r = rng.random()
        if r < 0.55:
            pt.of_hist_checkpoint(hist, table, cursor)
            undo.append((text, cursor))
            redo.clear()
            del undo[:-1000]
            pos = rng.randrange(len(text) + 1)
            if text and rng.random() < 0.3:
                count = rng.randrange(0, min(9, len(text) - pos) + 1)
                assert pt.of_pt_delete(table, pos, count)
                text = text[:pos] + text[pos + count:]
            else:
                word = rng.choice([b"a", b"xyz\n", "ệ".encode()])
                assert pt.of_pt_insert(table, pos, word, len(word), 0)
                text = text[:pos] + word + text[pos:]
            cursor = pos
        else:
            source, target, call = (undo, redo, pt.of_hist_undo) if r < 0.8 else (redo, undo, pt.of_hist_redo)
            got = call(hist, table, cursor)
            if not source:
                assert got == -1
                continue
            target.append((text, cursor))
            del undo[:-1000]
            text, cursor = source.pop()
            assert got == cursor
        assert read(pt, table) == text, step
        assert pt.of_pt_newlines(table) == text.count(b"\n")
