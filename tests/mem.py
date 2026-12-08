"""The server must stay small: numpy's OpenBLAS reserves ~23 MB per CPU thread (745 MB on a 32-thread PC) unless it
is limited to one thread before numpy is first imported."""
import ctypes
import ctypes.wintypes as w
import os
import sys

os.environ.pop("OPENBLAS_NUM_THREADS", None)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server"))
import stevecad  # noqa: E402,F401


class Counters(ctypes.Structure):
    _fields_ = [("cb", w.DWORD), ("faults", w.DWORD)] + [(n, ctypes.c_size_t) for n in "a b c d e f g h private".split()]


def private_mb():
    k = ctypes.windll.kernel32
    k.GetCurrentProcess.restype = w.HANDLE
    get = ctypes.windll.psapi.GetProcessMemoryInfo
    get.argtypes = [w.HANDLE, ctypes.c_void_p, w.DWORD]
    c = Counters()
    c.cb = ctypes.sizeof(c)
    get(k.GetCurrentProcess(), ctypes.byref(c), c.cb)
    return c.private / 2 ** 20


before = private_mb()
import numpy  # noqa: E402,F401

grew = private_mb() - before
ok = grew < 100
print("%s  numpy adds %.0f MB (limit 100)" % ("PASS" if ok else "FAIL", grew))
sys.exit(0 if ok else 1)
