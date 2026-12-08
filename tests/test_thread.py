import ctypes
import threading


def test_own_threads_see_their_own_context(lib):
    lib.of_thread_selftest.restype = ctypes.c_int64
    lib.of_thread_selftest.argtypes = [ctypes.c_size_t]
    for _ in range(5):
        assert lib.of_thread_selftest(32) == 32


def test_foreign_threads_get_a_context(lib):
    lib.of_tctx_current.restype = ctypes.c_void_p
    barrier = threading.Barrier(6)
    seen = []

    def worker():
        a = lib.of_tctx_current()
        barrier.wait()
        b = lib.of_tctx_current()
        seen.append((a, b))
        barrier.wait()

    threads = [threading.Thread(target=worker) for _ in range(6)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert all(a and a == b for a, b in seen)
    assert len({a for a, _ in seen}) == 6
    # the context points at itself
    assert all(ctypes.c_void_p.from_address(a).value == a for a, _ in seen)
