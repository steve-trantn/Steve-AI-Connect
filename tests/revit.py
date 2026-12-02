# Revit MCP server vs a FAKE add-in (named pipe served from Python): checks the protocol and the tool list.
# Run: python tests\revit.py   (needs the tool's venv: pywin32, mcp)
import sys, threading, json, os, time
sys.stdout.reconfigure(encoding="utf-8")
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server"))
import win32pipe, win32file
name = "\\\\.\\pipe\\steve-revit-%d" % os.getpid()
def serve():
    while True:
        h = win32pipe.CreateNamedPipe(name, win32pipe.PIPE_ACCESS_DUPLEX, win32pipe.PIPE_TYPE_BYTE | win32pipe.PIPE_WAIT, 1, 65536, 65536, 0, None)
        win32pipe.ConnectNamedPipe(h, None)
        buf = b""
        while not buf.endswith(b"\n"):
            buf += win32file.ReadFile(h, 65536)[1]
        req = json.loads(buf)
        if req["tool"] == "ping": res = {"ok": True, "result": {"pid": os.getpid(), "revit": "2026"}}
        elif req["tool"] == "boom": res = {"ok": False, "error": "Không có phần tử mã 5."}
        elif req["tool"] == "big": res = {"ok": True, "result": {"x": "é" * 300000}}
        else: res = {"ok": True, "result": {"echo": req}}
        win32file.WriteFile(h, (json.dumps(res, ensure_ascii=False) + "\n").encode())
        win32file.FlushFileBuffers(h); win32pipe.DisconnectNamedPipe(h); win32file.CloseHandle(h)
threading.Thread(target=serve, daemon=True).start(); time.sleep(0.3)
from stevecad import revit
print(revit._pipes())
print(revit.call("info", {"document": None, "x": 1}))
try: revit.call("boom")
except Exception as e: print("ERR", e)
print(len(revit.call("big")["x"]))
mcp = revit.build_revit()
import asyncio
tools = asyncio.run(mcp.list_tools())
print(len(tools), sorted(t.name for t in tools))
r = asyncio.run(mcp.call_tool("list_levels", {}))
print(str(r)[:300])
r = asyncio.run(mcp.call_tool("use_revit", {}))
print(str(r)[:300])
