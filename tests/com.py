"""COM layer (server/stevecad/com.py): a CAD that only answers 'busy' must be waited for, not reported as a defect.
Errors sent in (v1.8-v1.13.1, mostly AutoCAD): 'AttributeError: <unknown>.Count' - pywin32 swallows the com_error of the
name lookup, so busy_retry never saw RPC_E_CALL_REJECTED. No CAD needed. Run: <venv python> tests/com.py"""
import os
import sys

import pywintypes

sys.stdout.reconfigure(encoding="utf-8")
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server"))
from stevecad import com  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


BUSY = pywintypes.com_error(-2147418111, "Call was rejected by callee.", None, None)
UNKNOWN = pywintypes.com_error(-2147352570, "Unknown name.", None, None)


class Ole:
    """stands in for PyIDispatch: GetIDsOfNames answers from a plan (com_error or None = accepted)"""
    def __init__(self, plan):
        self.plan = plan

    def GetIDsOfNames(self, name):
        e = self.plan.pop(0) if self.plan else None
        if e:
            raise e
        return 1


class Late:
    """stands in for a late-bound CDispatch: fails like pywin32 does (bare AttributeError, no __context__) n times"""
    def __init__(self, plan, n):
        object.__setattr__(self, "_oleobj_", Ole(plan))
        object.__setattr__(self, "n", [n])

    def __getattr__(self, name):
        if self.n[0] > 0:
            self.n[0] -= 1
            raise AttributeError("<unknown>." + name)
        return 42


# pywin32 really drops the COM error: the AttributeError carries no context (the root cause)
try:
    import win32com.client.dynamic as dyn
    import inspect
    src = inspect.getsource(dyn.CDispatch.__getattr__)
    check("pywin32 nuốt lỗi COM của GetIDsOfNames (nguyên nhân gốc vẫn còn)", "except pythoncom.ole_error:" in src)
except Exception as e:
    print("SKIP  pywin32 source:", e)

check("CAD bận 2 lần rồi trả lời: tự chờ, có kết quả", com.Com(Late([BUSY, BUSY, None], 3)).Count == 42)

try:
    com.Com(Late([UNKNOWN], 9)).KhongCo
    check("thuộc tính không có thật vẫn là AttributeError", False)
except AttributeError:
    check("thuộc tính không có thật vẫn là AttributeError", True)

com.BUSY_WAIT_S = 0.4
try:
    com.Com(Late([BUSY] * 1000, 10 ** 6)).Count
    check("CAD bận mãi: báo 'CAD đang bận', không phải lỗi phần mềm", False)
except pywintypes.com_error as e:
    check("CAD bận mãi: báo 'CAD đang bận', không phải lỗi phần mềm", "đang bận" in com.com_message(e))

sys.exit(1 if fails else 0)
