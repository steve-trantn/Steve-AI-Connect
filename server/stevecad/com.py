"""COM plumbing: one dedicated STA thread talks to the CAD; every COM call is retried while the CAD says 'busy'."""
from __future__ import annotations

import concurrent.futures
import time

import pythoncom
import pywintypes
import win32com.client
import win32com.client.dynamic
from win32com.client.dynamic import CDispatch

# CAD flavours: product label + the ProgID registered in the Running Object Table
CADS = {
    "zwcad": {"label": "ZWCAD", "progid": "ZWCAD.Application"},
    "autocad": {"label": "AutoCAD", "progid": "AutoCAD.Application"},
}

RPC_E_CALL_REJECTED = -2147418111          # 0x80010001
RPC_E_SERVERCALL_RETRYLATER = -2147417846  # 0x8001010A
BUSY_CODES = (RPC_E_CALL_REJECTED, RPC_E_SERVERCALL_RETRYLATER)
BUSY_WAIT_S = 10.0

EXECUTOR = concurrent.futures.ThreadPoolExecutor(max_workers=1, thread_name_prefix="cad-sta",
                                                 initializer=pythoncom.CoInitialize)


def busy_retry(fn, *a, **k):
    """A call the CAD rejected because it was busy was never executed, so retrying it is safe."""
    deadline = time.monotonic() + BUSY_WAIT_S
    delay = 0.05
    while True:
        try:
            return fn(*a, **k)
        except (pywintypes.com_error, AttributeError) as e:
            # (Com.__getattr__ turns a name lookup the CAD rejected back into its com_error, see _getattr)
            ce = e if isinstance(e, pywintypes.com_error) else e.__context__
            busy = isinstance(ce, pywintypes.com_error) and ce.hresult in BUSY_CODES
            if busy and time.monotonic() < deadline:
                time.sleep(delay)
                delay = min(delay * 1.5, 0.5)
                continue
            if busy:
                raise ce from None
            raise


DISP_E_UNKNOWNNAME = -2147352570    # 0x80020006: the object really has no member of that name
DISP_E_MEMBERNOTFOUND = -2147352573  # 0x80020003


def _getattr(o, name):
    """getattr on a late-bound object, keeping the CAD's real answer. pywin32 swallows the com_error of the
    name lookup (GetIDsOfNames) and raises a bare AttributeError '<unknown>.Name' with no __context__, so a
    CAD that was only busy looked like a missing member and was never retried (AutoCAD: most errors sent in).
    Ask COM again: busy / disconnected come back as com_error (retried / reported as the CAD's state);
    a member that really does not exist stays an AttributeError."""
    try:
        return getattr(o, name)
    except AttributeError:
        if name.startswith("_"):
            raise
        try:
            o._oleobj_.GetIDsOfNames(name)
        except pywintypes.com_error as ce:
            if ce.hresult in (DISP_E_UNKNOWNNAME, DISP_E_MEMBERNOTFOUND):
                raise AttributeError(name) from None
            raise ce from None
        return getattr(o, name)   # the CAD answers now: the member exists


def _unwrap(v):
    if isinstance(v, Com):
        return object.__getattribute__(v, "_o")
    if isinstance(v, (list, tuple)):
        return type(v)(_unwrap(x) for x in v)
    return v


def late(o):
    """Always late-bound: a makepy (gen_py) cache left by other software changes property names and breaks
    entity-specific properties, so never use early-bound wrappers."""
    if isinstance(o, CDispatch) and type(o) is CDispatch:
        return o
    raw = getattr(o, "_oleobj_", o)
    return win32com.client.dynamic.Dispatch(raw.QueryInterface(pythoncom.IID_IDispatch))


def _is_com(x):
    return isinstance(x, CDispatch) or type(x).__name__ == "PyIDispatch" or (
        hasattr(type(x), "CLSID") and hasattr(x, "_oleobj_"))


def _wrap(v):
    if isinstance(v, Com):
        return v
    if _is_com(v):
        return Com(late(v))
    if isinstance(v, tuple) and v and any(_is_com(x) for x in v):
        return tuple(_wrap(x) for x in v)
    return v


class Com:
    """Thin proxy over a late-bound COM object: property reads, writes and method calls go through busy_retry,
    and COM objects coming back are proxied too."""
    __slots__ = ("_o",)

    def __init__(self, o):
        object.__setattr__(self, "_o", o)

    def __getattr__(self, name):
        o = object.__getattribute__(self, "_o")
        if name == "_oleobj_":
            return o._oleobj_
        v = busy_retry(_getattr, o, name)
        if callable(v) and not isinstance(v, CDispatch):
            def call(*a, **k):
                return _wrap(busy_retry(v, *(_unwrap(x) for x in a), **{n: _unwrap(x) for n, x in k.items()}))
            return call
        return _wrap(v)

    def __setattr__(self, name, value):
        busy_retry(setattr, object.__getattribute__(self, "_o"), name, _unwrap(value))

    def __repr__(self):
        return f"<Com {object.__getattribute__(self, '_o')!r}>"


# ---------- fast reading of drawing objects ----------
# Every question to the CAD crosses a process boundary (~0.7 ms). pywin32's late binding asks several per property (type
# info, name lookup, value): ~60 per object. Objects of one class number their members alike, so the numbers are looked up
# once per class and each property then costs one question.
_IDS: dict = {}             # (ObjectName, property) -> DISPID, or None: read it the ordinary way
_KIND_IDS: list = []        # DISPIDs under which ObjectName was seen (one in practice)


def forget_ids():
    """The numbers belong to one CAD version: called whenever the connection changes."""
    _IDS.clear()
    _KIND_IDS.clear()


_PLAIN = frozenset("""Handle Layer Color StartPoint EndPoint Length Center Radius StartAngle EndAngle Closed Coordinates Area
ArcLength Circumference InsertionPoint Height TextString StyleName EffectiveName Name Rotation XScaleFactor HasAttributes
MajorRadius MinorRadius PatternName Measurement TextOverride TextPosition Volume Centroid Linetype Lineweight""".split())


def _get(ole, dispid):
    return busy_retry(ole.Invoke, dispid, 0, pythoncom.DISPATCH_PROPERTYGET, True)


class Ent(Com):
    """A drawing object. Plain properties are read directly; everything else (methods, writes) works like Com."""
    __slots__ = ("_raw", "_late", "_kind")

    def __init__(self, raw):
        object.__setattr__(self, "_raw", raw)
        object.__setattr__(self, "_late", None)
        object.__setattr__(self, "_kind", None)

    @property
    def _o(self):
        o = object.__getattribute__(self, "_late")
        if o is None:
            o = busy_retry(late, object.__getattribute__(self, "_raw"))
            object.__setattr__(self, "_late", o)
        return o

    @property
    def _oleobj_(self):
        return object.__getattribute__(self, "_raw")

    @property
    def ObjectName(self):
        kind = object.__getattribute__(self, "_kind")
        if kind is not None:
            return kind
        raw = object.__getattribute__(self, "_raw")
        for i in _KIND_IDS:
            try:
                v = _get(raw, i)
            except pywintypes.com_error as e:
                if e.hresult in BUSY_CODES:
                    raise
                continue
            if isinstance(v, str) and _IDS.get((v, "ObjectName")) == i:   # a class already known to use this number
                kind = v
                break
        if kind is None:   # first object of its class: ask by name
            i = busy_retry(raw.GetIDsOfNames, "ObjectName")
            kind = _get(raw, i)
            _IDS[(kind, "ObjectName")] = i
            if i not in _KIND_IDS:
                _KIND_IDS.append(i)
        object.__setattr__(self, "_kind", kind)
        return kind

    def __getattr__(self, name):
        if name in _PLAIN:
            raw = object.__getattribute__(self, "_raw")
            key = (self.ObjectName, name)
            if key not in _IDS:
                try:
                    _IDS[key] = busy_retry(raw.GetIDsOfNames, name)
                except pywintypes.com_error as e:
                    if e.hresult not in (DISP_E_UNKNOWNNAME, DISP_E_MEMBERNOTFOUND):
                        raise
                    _IDS[key] = None
            i = _IDS[key]
            if i is None:
                raise AttributeError(name)
            return _get(raw, i)
        return Com.__getattr__(self, name)


class EntSet:
    """Selection set whose objects come back as Ent."""

    def __init__(self, ss):
        self._ss = ss
        self._ole = ss._oleobj_
        self._item = None

    @property
    def Count(self):
        return self._ss.Count

    def Item(self, i):
        if self._item is None:
            self._item = busy_retry(self._ole.GetIDsOfNames, "Item")
        return Ent(busy_retry(self._ole.Invoke, self._item, 0, pythoncom.DISPATCH_METHOD | pythoncom.DISPATCH_PROPERTYGET, True, i))

    def __getattr__(self, name):
        return getattr(self._ss, name)


class CadNotRunning(Exception):
    pass


class Connection:
    """Holds the Application object of the running CAD. Never starts a hidden CAD instance."""

    def __init__(self, cad: str, progid: str | None = None):
        if cad not in CADS:
            raise ValueError(f"cad must be one of {list(CADS)}")
        self.cad = cad
        self.label = CADS[cad]["label"]
        self.progids = [p for p in (progid, CADS[cad]["progid"]) if p]
        self._app = None

    @property
    def _app(self):
        return self.__dict__.get("_app_obj")

    @_app.setter
    def _app(self, a):
        self.__dict__["_app_obj"] = a
        forget_ids()

    def running(self) -> list[dict]:
        """Every running CAD of this kind that can be reached, newest first (several AutoCAD / Civil 3D versions can be open)."""
        ids = [self.progids[-1]]
        if self.cad == "autocad":
            ids += [f"AutoCAD.Application.{v}" for v in ("26.1", "26", "25.1", "25", "24.3", "24.2", "24.1", "24")]
        out, seen = [], set()
        for pid in ids:
            try:
                a = Com(late(busy_retry(pythoncom.GetActiveObject, pywintypes.IID(pid))))
                hwnd = int(a.HWND)
                if hwnd in seen:
                    continue
                seen.add(hwnd)
                out.append({"name": a.Name, "version": a.Version, "title": a.Caption, "app": a})
            except Exception:   # not registered, not running, or still starting
                continue
        return out

    def app(self) -> Com:
        if self._app is not None:
            try:
                self._app.Name
                return self._app
            except pywintypes.com_error:
                self._app = None
        last = None
        for pid in self.progids:
            try:
                clsid = pywintypes.IID(pid)
                unk = busy_retry(pythoncom.GetActiveObject, clsid)
                self._app = Com(late(unk))
                return self._app
            except pywintypes.com_error as e:
                last = e
        raise CadNotRunning(
            f"Không thấy {self.label} đang mở. Hãy mở {self.label} và một bản vẽ rồi thử lại "
            f"(server không tự khởi động {self.label}).") from last


def blocking_dialog(app) -> str | None:
    """Title of a modal dialog that blocks the CAD (its main window is disabled), if any."""
    try:
        import win32gui
        import win32process
        main = win32gui.GetAncestor(int(object.__getattribute__(app, "_o").HWND), 2)
        if win32gui.IsWindowEnabled(main):
            return None
        pid = win32process.GetWindowThreadProcessId(main)[1]
        found = []

        def cb(h, _):
            if (h != main and win32gui.IsWindowVisible(h) and win32gui.IsWindowEnabled(h)
                    and win32process.GetWindowThreadProcessId(h)[1] == pid and win32gui.GetWindowText(h)):
                found.append(win32gui.GetWindowText(h))
        win32gui.EnumWindows(cb, None)
        return found[0] if found else "(hộp thoại không tên)"
    except Exception:
        return None


def com_message(e: Exception) -> str:
    """Readable text for a COM error, including the CAD's own description when there is one."""
    if isinstance(e, pywintypes.com_error):
        hr, msg, exc, _ = (list(e.args) + [None] * 4)[:4]
        if hr in BUSY_CODES:
            return "CAD đang bận (đang chạy lệnh hoặc mở hộp thoại). Bấm Esc trong CAD rồi thử lại."
        desc = str(exc[2]).strip() if exc and len(exc) > 2 and exc[2] else ""
        return desc or msg or f"COM error {hr}"
    return f"{type(e).__name__}: {e}"
