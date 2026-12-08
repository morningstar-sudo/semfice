"""MVP matrix, stage 0 (see docs/MVP_TESTS.md).

T0.5 / T0.6 crash reports: test_crash.py. T0.7 window and golden pixels:
test_window.py, test_render.py. T0.8 clipboard 1 MB: test_clipboard.py.
"""
import ctypes
import random
import threading

import pytest


@pytest.fixture
def core(lib):
    p, n = ctypes.c_void_p, ctypes.c_size_t
    lib.of_arena_alloc_aligned.restype = p
    lib.of_arena_alloc_aligned.argtypes = [p, n, n]
    lib.of_tctx_current.restype = p
    lib.of_bigframe_selftest.restype = ctypes.c_int64
    return lib


def test_t0_1_exports_preserve_registers(core):
    # the number returned names the first register that was not preserved
    assert core.of_abi_selftest() == 0
    core.of_abi_clobber.restype = ctypes.c_int64
    core.of_abi_clobber.argtypes = [ctypes.c_int64, ctypes.c_int64]
    assert [core.of_abi_clobber(i, 7) for i in range(1000)] == [i + 7 for i in range(1000)]


def test_t0_2_64k_frame_on_a_fresh_thread(core):
    results = []
    threads = [threading.Thread(target=lambda: results.append(core.of_bigframe_selftest())) for _ in range(4)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert results == [6] * 4 and core.of_bigframe_selftest() == 6


def test_t0_3_free_list_ten_thousand_blocks(core):
    rng = random.Random(30)
    live = {}
    for step in range(10_000):
        size = int(2 ** rng.uniform(0, 20))                     # 1 B .. 1 MB
        address = core.of_heap_alloc(size)
        assert address and address % 16 == 0 and address not in live
        tag = bytes([step % 251])
        ctypes.memmove(address, tag, 1)
        ctypes.memmove(address + size - 1, tag, 1)
        live[address] = (size, tag)
        while len(live) > 64:
            victim = rng.choice(list(live))
            length, mark = live.pop(victim)
            assert ctypes.string_at(victim, 1) == mark
            assert ctypes.string_at(victim + length - 1, 1) == mark
            core.of_heap_free(victim)
    spans = sorted((a, a + n) for a, (n, _) in live.items())
    assert all(end <= start for (_, end), (start, _) in zip(spans, spans[1:]))
    for address in live:
        core.of_heap_free(address)


@pytest.mark.parametrize("alignment", [16, 64, 4096])
def test_t0_3_arena_alignment_and_reset(core, alignment):
    arena = core.of_arena_new(1 << 16)
    sizes = [1, 63, 64, 65, 1000, 100_000] * 20

    def fill():
        got = [core.of_arena_alloc_aligned(arena, n, alignment) for n in sizes]
        assert all(a and a % alignment == 0 for a in got)
        spans = sorted(zip(got, (a + n for a, n in zip(got, sizes))))
        assert all(end <= start for (_, end), (start, _) in zip(spans, spans[1:]))
        return got

    first = fill()
    core.of_arena_reset(arena)
    assert fill() == first                       # reset reuses, nothing leaks
    for bad in (0, 3, 8192):
        assert core.of_arena_alloc_aligned(arena, 8, bad) is None
    core.of_arena_destroy(arena)


def test_t0_4_threads_keep_their_own_context(core):
    barrier = threading.Barrier(8)
    errors = []

    def worker(number):
        context = core.of_tctx_current()
        epoch = ctypes.c_uint64.from_address(context + 16)
        scratch = ctypes.c_uint64.from_address(context + 24)
        arena = core.of_arena_new(4096)
        epoch.value, scratch.value = number, arena
        barrier.wait()
        for _ in range(200):
            if core.of_tctx_current() != context or epoch.value != number or scratch.value != arena:
                errors.append(number)
        barrier.wait()
        scratch.value = 0
        core.of_arena_destroy(arena)

    threads = [threading.Thread(target=worker, args=(i,)) for i in range(1, 9)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert not errors
