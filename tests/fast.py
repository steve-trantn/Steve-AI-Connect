"""Speed of the server without a CAD: (1) reading objects asks the CAD for each value once (names are looked up once per
object type, never per object); (2) tools/list carries no useless titles; (3) stdio: a library that loads numpy after the
server started must not hang, and a stray print must not reach the client. Run: <venv python> tests/fast.py"""
import asyncio
import json
import os
import subprocess
import sys
import tempfile
import threading

import pywintypes

sys.stdout.reconfigure(encoding="utf-8")
SRV = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server")
sys.path.insert(0, SRV)
from stevecad import com, drawing  # noqa: E402

fails = 0


def check(name, ok, extra=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + (f"  {extra}" if extra else ""))
    fails += 0 if ok else 1


calls = {"names": 0, "invoke": 0}
IDS = {"ObjectName": 1, "Handle": 2, "Layer": 3, "Color": 4, "StartPoint": 5, "EndPoint": 6, "Length": 7}


class Ole:
    """stands in for the PyIDispatch of one object; shift = this class numbers its members differently"""
    def __init__(self, vals, shift=0, busy=0):
        self.vals, self.shift, self.busy = vals, shift, busy

    def GetIDsOfNames(self, name):
        calls["names"] += 1
        if name not in self.vals:
            raise pywintypes.com_error(-2147352570, "Unknown name.", None, None)
        return IDS[name] + self.shift

    def Invoke(self, i, *_):
        calls["invoke"] += 1
        if self.busy:
            self.busy -= 1
            raise pywintypes.com_error(-2147418111, "Call was rejected by callee.", None, None)
        for n, k in IDS.items():
            if k + self.shift == i and n in self.vals:
                return self.vals[n]
        raise pywintypes.com_error(-2147352573, "Member not found.", None, None)


def line(h, **k):
    return com.Ent(Ole({"ObjectName": "AcDbLine", "Handle": h, "Layer": "TIM", "Color": 256, "StartPoint": (0.0, 0.0, 0.0),
                        "EndPoint": (3.0, 4.0, 0.0), "Length": 5.0}, **k))


com.forget_ids()
rows = [drawing.describe(line(str(i))) for i in range(50)]
check("đọc 50 đường: kết quả đúng", rows[7] == {"handle": "7", "type": "Line", "layer": "TIM", "start": [0, 0, 0], "end": [3, 4, 0], "length": 5.0}, rows[7])
check("mỗi giá trị hỏi CAD đúng một lần", calls["invoke"] <= 50 * 7 + 1, calls)
check("tên thuộc tính chỉ tra một lần cho cả loại", calls["names"] <= 7, calls)
odd = com.Ent(Ole({"ObjectName": "ZcDbLa", "Handle": "FF", "Layer": "KHAC", "Color": 1}, shift=40))
d = drawing.describe(odd)
check("đối tượng lạ (đánh số thuộc tính khác) vẫn đọc đúng", (d["handle"], d["type"], d["layer"], d["color"]) == ("FF", "La", "KHAC", 1), d)
check("CAD bận giữa chừng thì tự chờ", drawing.describe(line("A", busy=2))["handle"] == "A")

from stevecad.tools import build  # noqa: E402


def titles(o, parent=""):
    if isinstance(o, dict):
        return sum((k == "title" and parent != "properties") + titles(v, k) for k, v in o.items())
    return sum(titles(x) for x in o) if isinstance(o, list) else 0


ts = [t.model_dump(by_alias=True, exclude_none=True) for t in asyncio.run(build("zwcad", None, False).list_tools())]
check("danh sách tool không có 'title' thừa", titles([t["inputSchema"] for t in ts]) == 0)
size = len(json.dumps(ts, ensure_ascii=False, separators=(",", ":")))
hint = {t["name"]: t["annotations"] for t in ts}
check("xuất IFC, undo, mirror báo là có thể ghi đè", all(hint[n]["destructiveHint"] for n in ("export_ifc", "undo", "mirror")))
check("use_drawing, zoom_to không tự nhận là chỉ đọc", not any(hint[n]["readOnlyHint"] for n in ("use_drawing", "zoom_to")))

from stevecad import ifc, slim, work  # noqa: E402
from stevecad.revit import build_revit  # noqa: E402
cad_ = slim.safe_tools(build("zwcad", None, True))
safe = {"zwcad": cad_, "autocad": cad_, "revit": slim.safe_tools(build_revit())}
SAFE = os.path.join(SRV, "safe-tools.json")
if "--write" in sys.argv:
    json.dump(safe, open(SAFE, "w", encoding="utf-8", newline="\n"), indent=1)
check("safe-tools.json khớp với các tool (chạy lại với --write nếu đổi tool)", json.load(open(SAFE, encoding="utf-8")) == safe)
never = {"delete", "save", "command", "run_script", "export_ifc", "export_xlsx", "lisp_test", "lisp_save", "save_skill", "undo", "open_drawing",
         "culvert_batch", "create_block", "solid_boolean", "solid_slice"}
check("việc xoá, ghi file, chạy mã không nằm trong danh sách khỏi hỏi", not any(never & set(v) for v in safe.values()))
from mcp.server.fastmcp import FastMCP, Image  # noqa: E402
m = FastMCP("t")


@m.tool()
def rows_() -> list[dict]:
    return [{"a": 1, "chữ": "Cống"}, {"a": 2}]


@m.tool()
def pic() -> Image:
    return Image(data=b"x", format="png")


slim.slim(m)
r = asyncio.run(m.call_tool("rows_", {}))
check("kết quả gọn, gửi một lần", len(r) == 1 and r[0].text == '[{"a":1,"chữ":"Cống"},{"a":2}]', r)
check("ảnh vẫn là ảnh", asyncio.run(m.call_tool("pic", {}))[0].type == "image")

for c, bad in (("_.REGEN ", 0), ("_.ZOOM _E ", 0), ("_.-LAYER _S TIM(1)  ", 0), ("_.ERASE _ALL  ", 1), ("_.QSAVE ", 1), ("REGEN SHELL dir ", 1),
               ('(startapp "x") ', 1), ('(command (strcat "_.ER" "ASE") "ALL" "") ', 1), ('(setvar "OSMODE" 0) ', 0), ("(command", 1)):
    check(f"lệnh {'bị chặn' if bad else 'được gửi'}: {c.strip()}", bool(work.command_dangers(c)) == bool(bad), work.command_dangers(c))
dg = lambda s: len(work.check_lisp(s)["danger"])  # noqa: E731
check("LISP: open chỉ đọc thì qua, mở kiểu khác thì cảnh báo", (dg('(open "a.txt" "r")'), dg('(open "a.txt" "w")'), dg('(open "a.txt" m)'), dg('(open (strcat p "b") "r")')) == (0, 1, 1, 0))
check("LISP: lệnh thường không bị cảnh báo", dg('(command "_.LINE" p1 p2 "")') + dg("(while (> (getvar \"CMDACTIVE\") 0) (command pause))") + dg("(command)") == 0)

old = os.path.join(tempfile.mkdtemp(prefix="steve-ifc-"), "cu.ifc")
open(old, "w").write("cu")
try:
    ifc.check_new(old[:-4])
    check("không ghi đè IFC đã có", False)
except drawing.UserError:
    check("không ghi đè IFC đã có", ifc.check_new(old, True) == old)

check("danh sách tool dưới 56 KB", size < 56000, f"{size} byte, {len(ts)} tool")

# a real server process whose tool imports numpy late and prints
code = f"""
import sys; sys.path.insert(0, {SRV!r})
import run; run.own_stdio()
from mcp.server.fastmcp import FastMCP
m = FastMCP('t')
@m.tool()
def late() -> str:
    import os
    os.write(1, b'rac')
    import numpy, openpyxl
    return 'numpy ' + str(int(numpy.ones(3).sum()))
m.run('stdio')
"""
f = os.path.join(tempfile.mkdtemp(prefix="steve-fast-"), "s.py")
open(f, "w", encoding="utf-8").write(code)
p = subprocess.Popen([sys.executable, f], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
t = threading.Timer(25, lambda: subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True))
t.start()


def send(o):
    p.stdin.write((json.dumps(o) + "\n").encode())
    p.stdin.flush()


send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "1"}}})
p.stdout.readline()
send({"jsonrpc": "2.0", "method": "notifications/initialized"})
send({"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "late", "arguments": {}}})
ans = p.stdout.readline().decode("utf-8", "replace")
t.cancel()
check("nạp numpy sau khi máy chủ chạy: không treo, đầu ra sạch", ans.startswith("{") and "numpy 3" in ans, ans[:120])
p.stdin.close()
try:
    p.wait(10)
    check("đóng trợ lý thì máy chủ tự thoát", True)
except subprocess.TimeoutExpired:
    subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
    check("đóng trợ lý thì máy chủ tự thoát", False)
sys.exit(1 if fails else 0)
