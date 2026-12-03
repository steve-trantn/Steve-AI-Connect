"""Office MCP (server/stevecad/office.py): every tool on real files in a temp folder, plus the safety rules.
No Microsoft Office needed. Run: <venv python> tests/office.py"""
import asyncio
import json
import os
import subprocess
import sys
import tempfile

sys.stdout.reconfigure(encoding="utf-8")
TMP = tempfile.mkdtemp(prefix="steve-office-")
os.environ["LOCALAPPDATA"] = os.path.join(TMP, "local")          # backups and allowed-folder list stay in the temp folder
os.makedirs(os.environ["LOCALAPPDATA"], exist_ok=True)
WORK = os.path.join(TMP, "duan")
os.makedirs(WORK)
os.environ["STEVE_OFFICE_DIRS"] = WORK
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "server"))

from mcp.server.fastmcp.exceptions import ToolError  # noqa: E402

from stevecad import office  # noqa: E402

mcp = office.build_office()
fails = 0


def call(_tool, **args):
    r = asyncio.run(mcp.call_tool(_tool, args))
    # (content, structured) in mcp 1.x
    res = r[1] if isinstance(r, tuple) else r
    if isinstance(res, list):   # unstructured: one TextContent with the JSON
        res = json.loads(res[0].text)
    if isinstance(res, dict) and "result" in res and len(res) == 1:
        res = res["result"]
    return res


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else f"   {info}"))
    if not ok:
        fails += 1


def refused(_name, _tool, **args):
    name = _name
    try:
        call(_tool, **args)
        check(name, False, "không bị từ chối")
    except ToolError as e:
        check(name, True)
        return str(e)
    except Exception as e:  # noqa: BLE001
        msg = str(e)
        check(name, "ToolError" in type(e).__name__ or "Error executing tool" in msg, msg)
        return msg


P = lambda n: os.path.join(WORK, n)  # noqa: E731
tools = asyncio.run(mcp.list_tools())
check(f"có {len(tools)} tool", len(tools) >= 25, [t.name for t in tools])

# picture for the documents
from PIL import Image  # noqa: E402
Image.new("RGB", (400, 200), (30, 120, 200)).save(P("hinh.png"))

# ---------------- Word
r = call("word_create", path=P("bao-cao.docx"), blocks=[
    {"type": "heading", "text": "Báo cáo khối lượng {{du_an}}", "level": 1},
    {"type": "paragraph", "text": "Ngày {{ngay}}, đơn vị thi công.", "bold": True, "align": "center"},
    {"type": "bullets", "items": ["Đào đất", "Đắp K95"]},
    {"type": "numbered", "items": ["Bước 1", "Bước 2"]},
    {"type": "table", "rows": [["Hạng mục", "Đơn vị", "KL"], ["Bê tông", "m3", 12.5]]},
    {"type": "image", "path": P("hinh.png"), "width_cm": 8, "caption": "Hình 1"},
    {"type": "page_break"},
    {"type": "paragraph", "text": "Hết."}])
check("word_create", r.get("blocks") == 8 and os.path.isfile(P("bao-cao.docx")), r)
w = call("word_read", path=P("bao-cao.docx"))
check("word_read: đoạn và bảng", any("Báo cáo khối lượng" in p["text"] for p in w["paragraphs"]) and w["tables"][0]["cells"][1][2] == "12.5", w["tables"])
# a placeholder split over three runs (as Word often stores it)
import docx  # noqa: E402
d = docx.Document(P("bao-cao.docx"))
p = d.add_paragraph()
for t in ("Dự án: {{", "du_", "an}} - xong"):
    p.add_run(t).bold = True
d.save(P("bao-cao.docx"))
r = call("word_replace", path=P("bao-cao.docx"), replacements={"{{du_an}}": "Cầu Rồng", "{{ngay}}": "03/12/2026"}, output=P("bao-cao-dien.docx"))
check("word_replace: thay cả chữ bị tách nhiều run, ra file mới", r["replaced"]["{{du_an}}"] == 2 and r["replaced"]["{{ngay}}"] == 1, r)
d2 = docx.Document(P("bao-cao-dien.docx"))
last = d2.paragraphs[-1]
check("word_replace: giữ định dạng run", last.text == "Dự án: Cầu Rồng - xong" and last.runs[0].bold, last.text)
check("word_replace: file mẫu giữ nguyên", "{{du_an}}" in docx.Document(P("bao-cao.docx")).paragraphs[0].text)
r = call("word_add", path=P("bao-cao-dien.docx"), after=0, blocks=[{"type": "paragraph", "text": "Chèn sau tiêu đề"}])
check("word_add sau đoạn 0", docx.Document(P("bao-cao-dien.docx")).paragraphs[1].text == "Chèn sau tiêu đề", r)
r = call("word_table", path=P("bao-cao-dien.docx"), table=0, cells=[{"row": 1, "col": 2, "text": "13"}], add_rows=[["Cốt thép", "tấn", "2.1"]])
t = docx.Document(P("bao-cao-dien.docx")).tables[0]
check("word_table: sửa ô, thêm dòng", t.cell(1, 2).text == "13" and t.cell(2, 0).text == "Cốt thép", r)
n0 = len(docx.Document(P("bao-cao-dien.docx")).paragraphs)
r = call("word_delete", path=P("bao-cao-dien.docx"), paragraphs=[1])
check("word_delete", len(docx.Document(P("bao-cao-dien.docx")).paragraphs) == n0 - 1, r)
r = call("restore_backup", path=P("bao-cao-dien.docx"))
check("restore_backup: hoàn tác lần xoá", len(docx.Document(P("bao-cao-dien.docx")).paragraphs) == n0, r)
r = call("restore_backup", path=P("bao-cao-dien.docx"), list_only=True)
check("restore_backup: còn bản sao lưu (kể cả bản trước hoàn tác)", len(r["backups"]) >= 3, r)

# ---------------- Excel
r = call("excel_create", path=P("kl.xlsx"), sheets=[{"name": "KL", "rows": [["Hạng mục", "KL", "Đơn giá", "Thành tiền"], ["Bê tông", 12.5, 1500000, "=B2*C2"]]}])
check("excel_create", r["sheets"] == ["KL"], r)
r = call("excel_append", path=P("kl.xlsx"), sheet="KL", rows=[["Cốt thép", 2.1, 18000000, "=B3*C3"], ["Tổng", None, None, "=SUM(D2:D3)"]])
check("excel_append", r["first_row"] == 3 and r["rows_added"] == 2, r)
r = call("excel_read", path=P("kl.xlsx"), sheet="KL", values="formulas")
check("excel_read công thức", r["rows"][3][3] == "=SUM(D2:D3)" and r["rows"][1][1] == 12.5, r["rows"])
r = call("excel_read", path=P("kl.xlsx"))
check("excel_read giá trị: báo ô công thức chưa tính", r["note"] is not None, r)
r = call("excel_write", path=P("kl.xlsx"), sheet="Tong hop", start="B2", rows=[["Ghi chú", "Đã kiểm"], [1, 2]])
check("excel_write: tạo sheet mới", r["range"] == "B2:C3", r)
r = call("excel_find", path=P("kl.xlsx"), text="cốt thép")
check("excel_find", r["found"] and r["found"][0]["cell"] == "A3", r)
r = call("excel_format", path=P("kl.xlsx"), sheet="KL", range="A1:D1", bold=True, fill="FFD966", border=True, col_widths={"A": 30}, freeze="A2", autofilter=True)
import openpyxl  # noqa: E402
ws = openpyxl.load_workbook(P("kl.xlsx"))["KL"]
check("excel_format", ws["A1"].font.bold and ws["A1"].fill.fgColor.rgb.endswith("FFD966") and ws.column_dimensions["A"].width == 30 and ws.freeze_panes == "A2", r)
r = call("excel_format", path=P("kl.xlsx"), sheet="KL", range="C2:D4", number_format="#,##0")
check("excel_format số", openpyxl.load_workbook(P("kl.xlsx"))["KL"]["C2"].number_format == "#,##0", r)
r = call("excel_sheet", path=P("kl.xlsx"), action="copy", name="KL", new_name="KL (2)")
check("excel_sheet copy", "KL (2)" in r["sheets"], r)
r = call("excel_sheet", path=P("kl.xlsx"), action="delete", name="KL (2)")
check("excel_sheet delete", "KL (2)" not in r["sheets"], r)
i = call("excel_info", path=P("kl.xlsx"))
check("excel_info", [s["name"] for s in i["sheets"]] == ["KL", "Tong hop"], i)
for f in ('=WEBSERVICE("http://x.y")', "=cmd|' /C calc'!A0", '=HYPERLINK("\\\\srv\\a")', "=[book.xlsx]Sheet1!A1", '=CALL("kernel32","x")'):
    refused(f"công thức nguy hiểm bị chặn: {f}", "excel_write", path=P("kl.xlsx"), rows=[[f]])

# ---------------- PowerPoint
r = call("ppt_create", path=P("trinh-chieu.pptx"), slides=[
    {"layout": "title", "title": "Dự án {{du_an}}", "subtitle": "Báo cáo tiến độ"},
    {"layout": "content", "title": "Khối lượng", "bullets": ["Đào 1200 m3", {"text": "Trong đó đá 200 m3", "level": 1}], "notes": "Nói chậm"},
    {"layout": "title_only", "title": "Bảng", "table": [["Hạng mục", "KL"], ["Bê tông", "12.5"]]},
    {"layout": "blank", "image": {"path": P("hinh.png"), "width_cm": 20}}])
check("ppt_create", r["slides"] == 4, r)
pr = call("ppt_read", path=P("trinh-chieu.pptx"))
check("ppt_read", pr["slides"][1]["title"] == "Khối lượng" and pr["slides"][1]["notes"] == "Nói chậm" and any("table" in s for s in pr["slides"][2]["shapes"]), pr["slides"][1:3])
check("ppt_create: không để lại khung trống", all(s.get("text") for s in pr["slides"][0]["shapes"] if s["type"] == "PLACEHOLDER"), pr["slides"][0])
r = call("ppt_add", path=P("trinh-chieu.pptx"), at=1, slides=[{"layout": "section", "title": "Phần 2"}])
pr = call("ppt_read", path=P("trinh-chieu.pptx"))
check("ppt_add ở vị trí 1", pr["slides"][1]["title"] == "Phần 2" and len(pr["slides"]) == 5, [s["title"] for s in pr["slides"]])
r = call("ppt_replace", path=P("trinh-chieu.pptx"), replacements={"{{du_an}}": "Cầu Rồng", "12.5": "13"})
check("ppt_replace (cả trong bảng)", r["replaced"]["{{du_an}}"] == 1 and r["replaced"]["12.5"] == 1, r)
sh = [s for s in pr["slides"][2]["shapes"] if "text" in s][1]["shape"]
r = call("ppt_set_text", path=P("trinh-chieu.pptx"), slide=2, shape=sh, text=["Dòng 1", "Dòng 2"], notes="Ghi chú mới")
pr = call("ppt_read", path=P("trinh-chieu.pptx"))
check("ppt_set_text", any(s.get("text") == "Dòng 1\nDòng 2" for s in pr["slides"][2]["shapes"]) and pr["slides"][2]["notes"] == "Ghi chú mới", pr["slides"][2])
r = call("ppt_delete", path=P("trinh-chieu.pptx"), slides=[1])
pr = call("ppt_read", path=P("trinh-chieu.pptx"))
check("ppt_delete", len(pr["slides"]) == 4 and pr["slides"][1]["title"] == "Khối lượng", r)
import pptx  # noqa: E402
check("pptx mở lại được sau khi xoá slide", len(pptx.Presentation(P("trinh-chieu.pptx")).slides) == 4)

# ---------------- reading
for f in ("bao-cao-dien.docx", "kl.xlsx", "trinh-chieu.pptx"):
    r = call("read_document", path=P(f))
    check(f"read_document {f}", ("Cầu Rồng" in r["text"]) or ("Bê tông" in r["text"]), r["text"][:200])
r = call("list_files", folder=WORK, pattern="*.xlsx")
check("list_files lọc theo mẫu", [os.path.basename(x["path"]) for x in r["files"]] == ["kl.xlsx"], r)
i = call("office_info")
check("office_info: có thư mục thử", any(os.path.normcase(x) == os.path.normcase(os.path.realpath(WORK)) for x in i["allowed_folders"]), i)

# ---------------- safety
win = os.path.join(os.environ.get("SystemRoot", r"C:\Windows"), "win.ini")
refused("ngoài thư mục được phép", "read_document", path=win)
refused("đường mạng UNC", "read_document", path=r"\\127.0.0.1\c$\Windows\win.ini")
refused("đường tương đối", "read_document", path="kl.xlsx")
refused("luồng dữ liệu ẩn (ADS)", "read_document", path=P("kl.xlsx") + ":zone")
refused("không ghi đè file có sẵn", "excel_create", path=P("kl.xlsx"), sheets=[{"name": "A", "rows": [[1]]}])
r = call("excel_create", path=P("kl.xlsx"), sheets=[{"name": "A", "rows": [[1]]}], overwrite=True)
check("ghi đè khi overwrite=true (có sao lưu)", r["backup"] is True, r)
j = os.path.join(WORK, "lienket")
subprocess.run(["cmd", "/c", "mklink", "/J", j, os.path.dirname(win)], capture_output=True)
if os.path.isdir(j):
    refused("junction trỏ ra ngoài bị chặn", "read_document", path=os.path.join(j, "win.ini"))
open(P("macro.xlsm"), "wb").write(open(P("kl.xlsx"), "rb").read())
refused("file macro: không ghi", "excel_write", path=P("macro.xlsm"), rows=[[1]])
refused("ảnh ngoài thư mục được phép", "word_create", path=P("x.docx"), blocks=[{"type": "image", "path": os.path.join(os.path.dirname(win), "Web", "Wallpaper", "Windows", "img0.jpg")}])
check("thư mục cấm: cả ổ đĩa", office._forbidden_root("C:\\") is not None)
check("thư mục cấm: Windows", office._forbidden_root(os.path.dirname(win)) is not None)
check("thư mục cấm: thư mục người dùng", office._forbidden_root(os.path.expanduser("~")) is not None)
check("thư mục dự án thường: cho phép", office._forbidden_root(WORK) is None)
r = call("allow_folder", action="list")
check("allow_folder list", "allowed_folders" in r, r)

subprocess.run(["cmd", "/c", "rmdir", j], capture_output=True)
print("=== ALL PASSED ===" if not fails else f"FAILED: {fails}")
sys.exit(1 if fails else 0)
