import ctypes
import random
import threading


def fill(p, n, b):
    ctypes.memset(p, b, n)


def check(p, n, b):
    assert ctypes.string_at(p, n) == bytes([b]) * n


def test_alloc_alignment_and_integrity(lib):
    rng = random.Random(1)
    live = {}
    for step in range(4000):
        if live and rng.random() < 0.45:
            p = rng.choice(list(live))
            n, b = live.pop(p)
            check(p, n, b)
            lib.of_heap_free(p)
        else:
            n = rng.choice([0, 1, 15, 16, 17, 100, 4000, 32752, 32753, 100000])
            p = lib.of_heap_alloc(n)
            assert p and p % 16 == 0 and p not in live
            b = step & 255
            fill(p, n, b)
            live[p] = (n, b)
    for p, (n, b) in live.items():
        check(p, n, b)
        lib.of_heap_free(p)


def test_free_null_and_huge_request(lib):
    lib.of_heap_free(None)
    assert lib.of_heap_alloc(2**62) is None


def test_realloc_keeps_content(lib):
    p = lib.of_heap_realloc(None, 8)
    ctypes.memmove(p, b"semfice!", 8)
    for n in (24, 200, 5000, 70000, 300000, 10):
        p = lib.of_heap_realloc(p, n)
        assert p
        assert ctypes.string_at(p, 8) == b"semfice!"
    lib.of_heap_free(p)


def test_arena(lib):
    a = lib.of_arena_new(4096)
    for _ in range(3):
        blocks = []
        for i, n in enumerate([1, 100, 4000, 20000, 7] * 20):
            p = lib.of_arena_alloc(a, n)
            assert p and p % 16 == 0
            fill(p, n, i & 255)
            blocks.append((p, n, i & 255))
        for p, n, b in blocks:
            check(p, n, b)
        lib.of_arena_reset(a)
    lib.of_arena_destroy(a)


def test_alloc_multithreaded(lib):
    errors = []

    def worker(seed):
        rng = random.Random(seed)
        try:
            for _ in range(2000):
                n = rng.randrange(1, 500)
                p = lib.of_heap_alloc(n)
                fill(p, n, seed)
                check(p, n, seed)
                lib.of_heap_free(p)
        except Exception as e:  # reported on the main thread
            errors.append(e)

    threads = [threading.Thread(target=worker, args=(i,)) for i in range(1, 9)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert not errors
