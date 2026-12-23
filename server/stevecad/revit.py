"""Steve CAD MCP for Autodesk Revit.

Revit has no COM automation. A small add-in (revit/*.cs, loaded inside Revit) opens the named pipe
\\\\.\\pipe\\steve-revit-<pid> and runs every request on Revit's own thread. This module is the MCP server that talks
to that pipe: one JSON line in, one JSON line out, one connection per call.

Units on the wire: length mm, area m2, volume m3, angle degrees.
"""
from __future__ import annotations

import json
import os
import time
from typing import Annotated, Any

import pywintypes
import win32file
import win32pipe
from mcp.server.fastmcp import FastMCP, Image
from mcp.server.fastmcp.exceptions import ToolError
from mcp.types import ToolAnnotations
from pydantic import Field

from . import errlog

PIPE_PREFIX = "steve-revit-"
SKILLS_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "skills-revit")
USER_DIR = os.path.join(os.path.expanduser("~"), "Steve-CAD-AI", "skills")

Pt = Annotated[list[float], Field(min_length=2, max_length=3, description="[x, y] or [x, y, z], mm")]
Ids = Annotated[list[int], Field(description="Element ids (from list_elements / get_selection)")]
Doc = Annotated[str | None, Field(description="Title of another open document (list_documents). Empty = active")]

INSTRUCTIONS = """Điều khiển Revit đang mở trên máy người dùng (Steve CAD MCP, qua add-in Steve AI Connect).
- Luôn đọc dữ liệu thật bằng tool (info, list_levels, list_categories, list_elements, get_selection) trước khi trả lời về mô hình.
- "Các đối tượng này/đang chọn" = get_selection. Đơn vị vào/ra: chiều dài mm, diện tích m2, thể tích m3, góc độ.
- Mô hình lớn: luôn lọc list_elements theo category/level; xem list_categories trước. Mã phần tử (id) là số nguyên.
- Mỗi lần gọi tool sửa mô hình là MỘT bước Undo trong Revit. Sau khi sửa, nhắc người dùng có thể Ctrl+Z.
- Xoá, lưu, xuất file (IFC, Excel): nói với người dùng và chờ đồng ý trước. Sửa tham số type (target=type) ảnh hưởng mọi phần tử cùng type.
- Số liệu khối lượng lấy từ tham số của Revit: nêu nguồn (trường sources của quantities).
- Muốn xem kết quả: screenshot. Revit đang ở chế độ vẽ/chọn hoặc có hộp thoại thì tool báo hết giờ: nhờ người dùng thoát lệnh/đóng hộp thoại.
- Việc nhiều bước: list_skills rồi get_skill và làm theo."""


# ---------------------------------------------------------------- pipe client
class RevitNotRunning(Exception):
    pass


_pinned: int | None = None   # pid chosen with use_revit


def _pipes() -> list[int]:
    try:
        names = os.listdir("\\\\.\\pipe\\")
    except OSError:
        return []
    out = []
    for n in names:
        if n.startswith(PIPE_PREFIX) and n[len(PIPE_PREFIX):].isdigit():
            out.append(int(n[len(PIPE_PREFIX):]))
    return sorted(out)


def _raw(pid: int, tool: str, args: dict, timeout: float) -> dict:
    name = f"\\\\.\\pipe\\{PIPE_PREFIX}{pid}"
    h = None
    for _ in range(20):
        try:
            h = win32file.CreateFile(name, win32file.GENERIC_READ | win32file.GENERIC_WRITE, 0, None,
                                     win32file.OPEN_EXISTING, 0, None)
            break
        except pywintypes.error as e:
            if e.winerror == 231:   # all pipe instances busy: wait for the previous call
                try:
                    win32pipe.WaitNamedPipe(name, 3000)
                except pywintypes.error:
                    pass
                continue
            if e.winerror == 2:
                raise RevitNotRunning(f"Revit (pid {pid}) không còn mở.")
            raise
    if h is None:
        raise ToolError("Add-in Revit đang bận xử lý lệnh khác, thử lại sau ít giây.")
    try:
        win32pipe.SetNamedPipeHandleState(h, win32pipe.PIPE_READMODE_BYTE, None, None)
        req = json.dumps({"tool": tool, "args": args, "timeout": timeout}, ensure_ascii=False) + "\n"
        win32file.WriteFile(h, req.encode("utf-8"))
        buf = b""
        while not buf.endswith(b"\n"):
            try:
                _, chunk = win32file.ReadFile(h, 65536)
            except pywintypes.error as e:
                if e.winerror == 109 and buf:   # broken pipe after the full reply
                    break
                raise
            if not chunk:
                break
            buf += chunk
        return json.loads(buf.decode("utf-8"))
    finally:
        win32file.CloseHandle(h)


def _pick_pid() -> int:
    pids = _pipes()
    if _pinned and _pinned in pids:
        return _pinned
    if not pids:
        raise ToolError("Không thấy Revit có add-in Steve AI Connect. Nhờ người dùng mở Revit (và bấm "
                        "\"Always Load\" khi Revit hỏi về add-in lần đầu). Chưa cài add-in thì chạy lại Setup "
                        "hoặc liên hệ Steve Tran, 0987 779 228.")
    if len(pids) > 1:
        raise ToolError("Có nhiều Revit đang mở (pid " + ", ".join(map(str, pids)) +
                        "). Gọi use_revit để chọn đúng bản trước.")
    return pids[0]


def call(tool: str, args: dict | None = None, timeout: float = 60) -> Any:
    args = {k: v for k, v in (args or {}).items() if v is not None}
    pid = _pick_pid()
    try:
        r = _raw(pid, tool, args, timeout)
    except RevitNotRunning as e:
        raise ToolError(str(e))
    except pywintypes.error as e:
        errlog.record("revit.pipe", e)
        raise ToolError(f"Mất kết nối với Revit ({e.strerror}). Revit có thể đã đóng hoặc đang treo.")
    if not r.get("ok"):
        raise ToolError(r.get("error") or "Revit báo lỗi không rõ.")
    return r.get("result")


# ---------------------------------------------------------------- server
def build_revit() -> FastMCP:
    mcp = FastMCP("steve-cad-revit", instructions=INSTRUCTIONS)
    ro = ToolAnnotations(readOnlyHint=True, destructiveHint=False, idempotentHint=True, openWorldHint=False)
    wr = ToolAnnotations(readOnlyHint=False, destructiveHint=False, openWorldHint=False)
    de = ToolAnnotations(readOnlyHint=False, destructiveHint=True, openWorldHint=False)

    # ---- connection
    @mcp.tool(annotations=ro)
    def use_revit(pid: Annotated[int | None, Field(description="pid của Revit cần dùng; bỏ trống để chỉ xem danh sách")] = None) -> dict:
        """Liệt kê các Revit đang mở có add-in và (nếu có pid) ghim Revit đó làm việc. Cần khi mở nhiều Revit cùng lúc."""
        global _pinned
        out = []
        for p in _pipes():
            try:
                r = _raw(p, "ping", {}, 5)
                out.append(r.get("result") if r.get("ok") else {"pid": p, "error": r.get("error")})
            except Exception as e:  # noqa: BLE001
                out.append({"pid": p, "error": str(e)})
        if pid is not None:
            if pid not in _pipes():
                raise ToolError(f"Không có Revit pid {pid}.")
            _pinned = pid
        return {"revit": out, "using": _pinned or (out[0]["pid"] if len(out) == 1 and "pid" in out[0] else None)}

    # ---- read
    @mcp.tool(annotations=ro)
    def info(document: Doc = None) -> dict:
        """Bắt đầu từ đây: bản Revit, dự án (tên, đường dẫn, đã sửa chưa), đơn vị hiển thị, view đang mở, số level, số phần tử đang chọn."""
        return call("info", {"document": document})

    @mcp.tool(annotations=ro)
    def list_documents() -> dict:
        """Các tài liệu Revit đang mở (dự án, family) và cái nào đang active."""
        return call("list_documents")

    @mcp.tool(annotations=ro)
    def list_levels(document: Doc = None) -> dict:
        """Các level (tên, mã, cao độ mm), thấp đến cao."""
        return call("list_levels", {"document": document})

    @mcp.tool(annotations=ro)
    def list_views(view_type: Annotated[str | None, Field(description="FloorPlan, CeilingPlan, Elevation, Section, ThreeD, Schedule, DrawingSheet, Legend...")] = None,
                   templates: Annotated[bool, Field(description="true = chỉ view template")] = False, document: Doc = None) -> dict:
        """Các view của dự án (mã, tên, loại, level, tỷ lệ)."""
        return call("list_views", {"view_type": view_type, "templates": templates, "document": document})

    @mcp.tool(annotations=ro)
    def list_categories(all: Annotated[bool, Field(description="true = cả category chưa có phần tử")] = False, document: Doc = None) -> dict:
        """Các category có phần tử trong dự án kèm số lượng (tường, sàn, cột, cửa...). Xem trước khi lọc list_elements."""
        return call("list_categories", {"all": all, "document": document})

    @mcp.tool(annotations=ro)
    def list_elements(category: Annotated[str | None, Field(description="Tên category (Walls / Tường) hoặc OST_Walls")] = None,
                      level: Annotated[str | None, Field(description="Tên level")] = None,
                      type: Annotated[str | None, Field(description="Một phần tên type hoặc 'Family: Type'")] = None,
                      name_contains: str | None = None,
                      where: Annotated[dict | None, Field(description='Lọc theo tham số: {"param":"Mark","op":"=","value":"A1"}. op: = != contains empty > < >= <= (số so sánh theo giá trị hiển thị)')] = None,
                      view_id: Annotated[int | None, Field(description="Chỉ phần tử nhìn thấy trong view này")] = None,
                      types: Annotated[bool, Field(description="true = liệt kê type thay vì phần tử")] = False,
                      count_only: bool = False, limit: int = 200, offset: int = 0, document: Doc = None) -> dict:
        """Liệt kê phần tử, có lọc và phân trang. Bắt buộc có ít nhất một bộ lọc (mô hình rất lớn)."""
        return call("list_elements", dict(category=category, level=level, type=type, name_contains=name_contains, where=where,
                                          view_id=view_id, types=types or None, count_only=count_only or None,
                                          limit=limit, offset=offset, document=document))

    @mcp.tool(annotations=ro)
    def get_element(id: int, include_type: Annotated[bool, Field(description="true = kèm tham số của type")] = False, document: Doc = None) -> dict:
        """Chi tiết một phần tử: category, family/type, level, vị trí, hộp bao, toàn bộ tham số (giá trị hiển thị theo đơn vị dự án)."""
        return call("get_element", {"id": id, "include_type": include_type or None, "document": document})

    @mcp.tool(annotations=ro)
    def get_selection() -> dict:
        """Các phần tử người dùng đang chọn trong Revit."""
        return call("get_selection")

    @mcp.tool(annotations=ro)
    def list_types(category: str | None = None, name_contains: str | None = None, document: Doc = None) -> dict:
        """Các type có trong dự án (loại tường, sàn, family symbol...) để dùng khi vẽ / đặt family. Family chưa nạp thì không có ở đây."""
        return call("list_types", {"category": category, "name_contains": name_contains, "document": document})

    @mcp.tool(annotations=ro)
    def list_rooms(level: str | None = None, document: Doc = None) -> dict:
        """Phòng (Room): số, tên, level, diện tích m2, chu vi; kèm tổng diện tích. Phòng chưa đặt có placed=false."""
        return call("list_rooms", {"level": level, "document": document})

    @mcp.tool(annotations=ro)
    def quantities(category: str | None = None, ids: Ids | None = None,
                   group_by: Annotated[str, Field(description="Ghép bằng +: type, level, category, hoặc tên một tham số. Ví dụ 'type+level'")] = "type",
                   level: str | None = None, type: str | None = None,
                   where: dict | None = None, view_id: int | None = None, document: Doc = None) -> dict:
        """Bóc khối lượng: số lượng, chiều dài (m), diện tích (m2), thể tích (m3) theo nhóm, kèm tổng và NGUỒN từng số (tên tham số Revit)."""
        return call("quantities", dict(category=category, ids=ids, group_by=group_by, level=level, type=type, where=where,
                                       view_id=view_id, document=document), 120)

    @mcp.tool(annotations=ro)
    def list_schedules(document: Doc = None) -> dict:
        """Các bảng thống kê (schedule) có sẵn trong dự án."""
        return call("list_schedules", {"document": document})

    @mcp.tool(annotations=ro)
    def get_schedule(id: int, document: Doc = None) -> dict:
        """Nội dung một bảng thống kê (đầu bảng + các dòng, đúng chữ đang hiển thị)."""
        return call("get_schedule", {"id": id, "document": document}, 120)

    @mcp.tool(annotations=ro)
    def list_sheets(document: Doc = None) -> dict:
        """Các sheet (số, tên) và view đặt trên mỗi sheet."""
        return call("list_sheets", {"document": document})

    @mcp.tool(annotations=ro)
    def list_links(document: Doc = None) -> dict:
        """Các Revit link (mô hình liên kết) và đã nạp chưa."""
        return call("list_links", {"document": document})

    @mcp.tool(annotations=ro)
    def list_warnings(limit: int = 200, document: Doc = None) -> dict:
        """Cảnh báo của mô hình (Review Warnings): tổng, nhóm theo nội dung, chi tiết kèm mã phần tử."""
        return call("list_warnings", {"limit": limit, "document": document}, 120)

    @mcp.tool(annotations=ro)
    def screenshot(view_id: Annotated[int | None, Field(description="Bỏ trống = view đang mở")] = None,
                   width: Annotated[int, Field(description="Cạnh dài, pixel (400-4000)")] = 1600) -> Image:
        """Chụp một view của Revit ra ảnh PNG (không chụp màn hình, xuất trực tiếp từ view)."""
        r = call("screenshot", {"view_id": view_id, "width": width}, 120)
        with open(r["path"], "rb") as f:
            data = f.read()
        return Image(data=data, format="png")

    @mcp.tool(annotations=ro)
    def pick_objects(prompt: str = "Chọn phần tử rồi bấm Finish") -> dict:
        """Nhờ người dùng chọn phần tử trên màn hình Revit (chờ tối đa 5 phút)."""
        return call("pick_objects", {"prompt": prompt}, 300)

    @mcp.tool(annotations=ro)
    def pick_points(count: int = 1, prompt: str = "Chọn điểm") -> dict:
        """Nhờ người dùng bấm điểm trên view Revit (mm). Chờ tối đa 5 phút."""
        return call("pick_points", {"count": count, "prompt": prompt}, 300)

    # ---- write
    @mcp.tool(annotations=wr)
    def set_params(ids: Ids, params: Annotated[dict, Field(description='{"Mark":"A1","Comments":"..."}; số chiều dài theo đơn vị hiển thị của dự án')],
                   target: Annotated[str, Field(description="instance (mặc định) hoặc type (sửa type, ảnh hưởng mọi phần tử cùng type)")] = "instance",
                   document: Doc = None) -> dict:
        """Sửa tham số của nhiều phần tử một lần (một bước Undo). Báo rõ phần tử/tham số nào không sửa được."""
        return call("set_params", {"ids": ids, "params": params, "target": target, "document": document})

    @mcp.tool(annotations=wr)
    def create_wall(points: Annotated[list[Pt], Field(description="Các điểm trên đường tim tường, mm; nhiều điểm = chuỗi tường")],
                    level: str | None = None, wall_type: Annotated[str | None, Field(description="Tên type hoặc 'Family: Type' (list_types category=Walls)")] = None,
                    height: Annotated[float, Field(description="Chiều cao tường, mm")] = 3000, base_offset: float = 0,
                    closed: Annotated[bool, Field(description="true = nối điểm cuối về điểm đầu")] = False,
                    structural: bool = False, document: Doc = None) -> dict:
        """Vẽ tường theo các điểm (mm). Trả về mã các tường mới."""
        return call("create_wall", dict(points=points, level=level, wall_type=wall_type, height=height, base_offset=base_offset,
                                        closed=closed or None, structural=structural or None, document=document))

    @mcp.tool(annotations=wr)
    def create_floor(points: Annotated[list[Pt], Field(description="Đường bao khép kín của sàn, mm, không lặp điểm đầu")],
                     level: str | None = None, floor_type: str | None = None, document: Doc = None) -> dict:
        """Tạo sàn từ đường bao (mm) tại một level."""
        return call("create_floor", dict(points=points, level=level, floor_type=floor_type, document=document))

    @mcp.tool(annotations=wr)
    def create_level(elevation: Annotated[float, Field(description="Cao độ, mm")], name: str | None = None, document: Doc = None) -> dict:
        """Tạo level mới."""
        return call("create_level", {"elevation": elevation, "name": name, "document": document})

    @mcp.tool(annotations=wr)
    def place_family(type: Annotated[str, Field(description="Tên family type hoặc 'Family: Type'; family phải đã nạp trong dự án")],
                     point: Pt, level: str | None = None, rotation: Annotated[float, Field(description="độ")] = 0,
                     host_id: Annotated[int | None, Field(description="Mã tường/sàn chủ, cho cửa đi, cửa sổ...")] = None,
                     category: str | None = None, document: Doc = None) -> dict:
        """Đặt một family instance (cột, cửa, thiết bị...) tại điểm (mm), có thể gắn vào host."""
        return call("place_family", dict(type=type, point=point, level=level, rotation=rotation or None, host_id=host_id,
                                         category=category, document=document))

    @mcp.tool(annotations=wr)
    def move(ids: Ids, vector: Annotated[Pt, Field(description="Độ dời [dx, dy, dz], mm")], document: Doc = None) -> dict:
        """Dời các phần tử theo vector (mm)."""
        return call("move", {"ids": ids, "vector": vector, "document": document})

    @mcp.tool(annotations=wr)
    def copy(ids: Ids, vector: Pt, document: Doc = None) -> dict:
        """Sao chép phần tử, đặt cách vector (mm). Trả về mã phần tử mới."""
        return call("copy", {"ids": ids, "vector": vector, "document": document})

    @mcp.tool(annotations=wr)
    def rotate(ids: Ids, center: Pt, angle: Annotated[float, Field(description="độ, ngược chiều kim đồng hồ nhìn từ trên")], document: Doc = None) -> dict:
        """Xoay phần tử quanh trục đứng đi qua điểm center (mm)."""
        return call("rotate", {"ids": ids, "center": center, "angle": angle, "document": document})

    @mcp.tool(annotations=de)
    def delete(ids: Ids, document: Doc = None) -> dict:
        """Xoá phần tử. Revit có thể xoá kèm phần tử phụ thuộc (kết quả có báo). Phải được người dùng đồng ý trước."""
        return call("delete", {"ids": ids, "document": document})

    @mcp.tool(annotations=wr)
    def select(ids: Ids | None = None, show: Annotated[bool, Field(description="true = cuộn/zoom tới phần tử")] = False) -> dict:
        """Chọn (highlight) phần tử trong Revit để người dùng thấy. ids rỗng = bỏ chọn."""
        return call("select", {"ids": ids or [], "show": show or None})

    @mcp.tool(annotations=wr)
    def set_view(view_id: int | None = None, name: str | None = None) -> dict:
        """Mở một view (theo mã hoặc tên) làm view đang làm việc."""
        return call("set_view", {"view_id": view_id, "name": name})

    @mcp.tool(annotations=de)
    def export_ifc(path: Annotated[str, Field(description="Đường dẫn đầy đủ file .ifc")], version: Annotated[str, Field(description="IFC4 (mặc định), IFC2x3CV2, IFC4RV, IFC4DTV...")] = "IFC4",
                   base_quantities: bool = True, view_id: int | None = None, document: Doc = None) -> dict:
        """Xuất mô hình ra IFC bằng bộ xuất của Revit. Ghi file ra đĩa: báo người dùng trước, UNDO không hoàn tác được."""
        return call("export_ifc", dict(path=path, version=version, base_quantities=base_quantities, view_id=view_id, document=document), 600)

    @mcp.tool(annotations=de)
    def save(document: Doc = None) -> dict:
        """Lưu dự án (ghi đè file). Phải được người dùng đồng ý trước."""
        return call("save", {"document": document}, 300)

    @mcp.tool(annotations=wr)
    def undo() -> dict:
        """Hoàn tác một bước trong Revit (như Ctrl+Z). Việc xảy ra sau khi lệnh hiện tại kết thúc."""
        return call("undo")

    @mcp.tool(annotations=wr)
    def redo() -> dict:
        """Làm lại một bước vừa hoàn tác."""
        return call("redo")

    @mcp.tool(annotations=de)
    def export_xlsx(path: Annotated[str, Field(description="Đường dẫn đầy đủ file .xlsx")], headers: list[str],
                    rows: Annotated[list[list], Field(description="Các dòng dữ liệu (lấy từ quantities, get_schedule...)")],
                    sheet: str = "Steve AI") -> dict:
        """Ghi bảng ra file Excel (ví dụ khối lượng từ quantities). Ghi file ra đĩa: báo người dùng trước."""
        from openpyxl import Workbook
        from openpyxl.styles import Font
        if not path.lower().endswith(".xlsx"):
            raise ToolError("path phải có đuôi .xlsx")
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        wb = Workbook()
        ws = wb.active
        ws.title = sheet[:31]
        ws.append(headers)
        for c in ws[1]:
            c.font = Font(bold=True)
        for r in rows:
            ws.append(r)
        for i, h in enumerate(headers, 1):
            width = max([len(str(h))] + [len(str(r[i - 1])) for r in rows if len(r) >= i]) + 2
            ws.column_dimensions[ws.cell(1, i).column_letter].width = min(width, 60)
        wb.save(path)
        return {"path": path, "rows": len(rows)}

    # ---- skills
    @mcp.tool(annotations=ro)
    def list_skills() -> list[dict]:
        """Các skill (quy trình nhiều bước) cho Revit."""
        return [{"name": k, "description": v["description"]} for k, v in _skills().items()]

    @mcp.tool(annotations=ro)
    def get_skill(name: str) -> str:
        """Nội dung một skill: đọc rồi làm theo từng bước."""
        sk = _skills().get(name)
        if not sk:
            raise ToolError("Không có skill '" + name + "'. Xem list_skills.")
        return sk["body"]

    from .slim import slim
    return slim(mcp)


def _skills() -> dict[str, dict]:
    import re
    out: dict[str, dict] = {}
    for base in (SKILLS_DIR,):
        if not os.path.isdir(base):
            continue
        for name in sorted(os.listdir(base)):
            f = os.path.join(base, name, "SKILL.md")
            if not os.path.isfile(f):
                continue
            text = open(f, encoding="utf-8-sig").read()
            meta = {"name": name, "description": ""}
            m = re.match(r"^---\s*\n(.*?)\n---\s*\n", text, re.S)
            if m:
                for line in m.group(1).splitlines():
                    if ":" in line:
                        k, v = line.split(":", 1)
                        meta[k.strip()] = v.strip()
                text = text[m.end():]
            meta["body"] = text.strip()
            out[meta["name"]] = meta
    return out
