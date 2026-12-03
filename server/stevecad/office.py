"""Steve AI Connect MCP for Office files: Word (.docx), Excel (.xlsx), PowerPoint (.pptx).

Works on the files themselves with python-docx, openpyxl and python-pptx: Microsoft Office does not have to be installed
(the files also open in WPS / LibreOffice). Written for this product, after reviewing the open-source Office MCP servers
(none was both maintained and compatible with mcp 1.x; see CAD/Office/README.md).

Safety rules, enforced here and not left to the AI:
- Only inside allowed folders: Documents, Desktop, Downloads, OneDrive, the AI workspace, and folders the PERSON added
  with allow_folder (a Windows folder dialog: the AI cannot add a folder by itself). Network paths (\\\\server\\share)
  and alternate data streams are refused; links and junctions are resolved before the check.
- Never overwrites a file it did not change itself without overwrite=true; every change first copies the file to a
  backup (restore_backup undoes it).
- No macros: .docm/.xlsm/.pptm are read only; Excel formulas that run code or reach the network are refused.
- No network access at all.
"""
from __future__ import annotations

import datetime as _dt
import fnmatch
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
from typing import Annotated, Any

from mcp.server.fastmcp import FastMCP
from mcp.server.fastmcp.exceptions import ToolError
from mcp.types import ToolAnnotations
from pydantic import Field

from . import errlog

HOME = os.path.join(os.environ.get("LOCALAPPDATA", os.path.expanduser("~")), "SteveCADConnect")
FOLDERS_FILE = os.path.join(HOME, "office-folders.json")
BACKUP_DIR = os.path.join(HOME, "office-backup")
WORKSPACE = os.path.join(os.path.expanduser("~"), "Steve-CAD-AI")
MAX_BYTES = 100 * 1024 * 1024
KEEP_BACKUPS = 10

WORD = (".docx",)
EXCEL = (".xlsx",)
PPT = (".pptx",)
MACRO = (".docm", ".xlsm", ".pptm", ".dotm", ".xltm", ".potm")
READABLE = WORD + EXCEL + PPT + MACRO + (".pdf", ".txt", ".csv", ".md", ".json", ".xml")
IMAGES = (".png", ".jpg", ".jpeg", ".gif", ".bmp", ".tif", ".tiff")
OPENABLE = WORD + EXCEL + PPT + (".pdf", ".txt", ".csv", ".md") + IMAGES

INSTRUCTIONS = """Làm việc với file Word (.docx), Excel (.xlsx), PowerPoint (.pptx) trên máy người dùng (Steve AI Connect, không cần cài Office).
- Bắt đầu: office_info (thư mục được phép). File ngoài các thư mục đó: gọi allow_folder để NGƯỜI DÙNG tự chọn thư mục trên màn hình.
- Đọc trước khi sửa: word_read / excel_read / ppt_read, hoặc read_document cho PDF, file dài.
- Tạo file mới không ghi đè file có sẵn (trừ overwrite=true khi người dùng đồng ý). Muốn giữ bản gốc: dùng tham số output để lưu ra file mới.
- Mỗi lần sửa có bản sao lưu: restore_backup để hoàn tác. Sau khi sửa, nói cho người dùng biết.
- File đang mở trong Word/Excel thì không ghi được: nhờ người dùng đóng file, hoặc lưu ra tên khác.
- Công thức Excel do tool ghi chưa có kết quả tính cho tới khi mở file trong Excel; excel_read(values="formulas") để xem công thức.
- Không xử lý file macro (.xlsm, .docm, .pptm) ngoài việc đọc chữ. Không có tool tải gì từ Internet."""


# ---------------------------------------------------------------- allowed folders
def _shell_folder(name: str, fallback: str) -> str | None:
    """Documents / Desktop / Downloads as Explorer has them (also when moved to OneDrive or another drive).
    Read from the registry: win32com.shell would load COM, which hangs while the stdio thread is reading stdin."""
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders") as k:
            v, _ = winreg.QueryValueEx(k, name)
            v = os.path.expandvars(v)
            if os.path.isdir(v):
                return v
    except OSError:
        pass
    p = os.path.join(os.path.expanduser("~"), fallback)
    return p if os.path.isdir(p) else None


def _saved_folders() -> list[str]:
    try:
        with open(FOLDERS_FILE, encoding="utf-8") as f:
            return [x for x in json.load(f) if isinstance(x, str)]
    except (OSError, ValueError):
        return []


def _real(p: str) -> str:
    return os.path.normcase(os.path.realpath(os.path.abspath(p))).rstrip("\\/")


def allowed_folders() -> list[str]:
    cand = [_shell_folder("Personal", "Documents"), _shell_folder("Desktop", "Desktop"),
            _shell_folder("{374DE290-123F-4565-9164-39C4925E467B}", "Downloads"), WORKSPACE,
            os.environ.get("OneDrive"), os.environ.get("OneDriveCommercial"), os.environ.get("OneDriveConsumer")]
    cand += _saved_folders()
    cand += [x for x in os.environ.get("STEVE_OFFICE_DIRS", "").split(";") if x.strip()]
    out, seen = [], set()
    for c in cand:
        if not c or not os.path.isdir(c) or c.startswith(("\\\\", "//")):
            continue
        r = _real(c)
        if r not in seen:
            seen.add(r)
            out.append(os.path.realpath(c))
    return out


def _forbidden_root(p: str) -> str | None:
    """A folder the person may not allow: a whole drive, Windows, Program Files, the user profile root, AppData."""
    r = _real(p)
    if re.fullmatch(r"[a-z]:", r):
        return "cả một ổ đĩa"
    bad = [os.environ.get("SystemRoot"), os.environ.get("ProgramFiles"), os.environ.get("ProgramFiles(x86)"),
           os.environ.get("ProgramData"), os.environ.get("APPDATA"), os.environ.get("LOCALAPPDATA")]
    for b in bad:
        if b and (r == _real(b) or r.startswith(_real(b) + "\\")):
            return "thư mục hệ thống / chương trình"
    if r == _real(os.path.expanduser("~")):
        return "cả thư mục người dùng"
    return None


def check_path(path: str, *, exts: tuple[str, ...] | None = None, must_exist: bool = True, write: bool = False) -> str:
    """The real path of a file the tools may touch, or ToolError."""
    if not path or not str(path).strip():
        raise ToolError("Thiếu đường dẫn file.")
    p = os.path.expandvars(os.path.expanduser(str(path).strip().strip('"')))
    if p.startswith(("\\\\", "//")):
        raise ToolError("Không làm việc với đường mạng (\\\\máy\\thư mục). Chép file về máy rồi thử lại.")
    if not os.path.isabs(p):
        raise ToolError("Cần đường dẫn đầy đủ, ví dụ C:\\Users\\...\\Documents\\bao-cao.docx.")
    if ":" in p[2:]:
        raise ToolError("Đường dẫn không hợp lệ.")
    real = os.path.realpath(p)
    if real.startswith(("\\\\", "//")) and not real.startswith("\\\\?\\"):
        raise ToolError("File này trỏ ra đường mạng: không làm việc được.")
    rn = _real(real)
    roots = allowed_folders()
    if not any(rn == _real(r) or rn.startswith(_real(r) + "\\") for r in roots):
        raise ToolError(f"'{p}' nằm ngoài các thư mục được phép. Nhờ người dùng gọi allow_folder để chọn thư mục này "
                        f"(đang cho phép: {'; '.join(roots)}).")
    ext = os.path.splitext(real)[1].lower()
    if write and ext in MACRO:
        raise ToolError("File có macro (.xlsm/.docm/.pptm): chỉ được đọc, không sửa. Lưu ra file .xlsx/.docx/.pptx khác.")
    if exts and ext not in exts:
        raise ToolError(f"Cần file {', '.join(exts)} (đang là '{ext or 'không có đuôi'}').")
    if must_exist:
        if not os.path.isfile(real):
            raise ToolError(f"Không có file '{p}'.")
        if os.path.getsize(real) > MAX_BYTES:
            raise ToolError("File quá lớn (trên 100 MB).")
    elif not os.path.isdir(os.path.dirname(real)):
        raise ToolError(f"Không có thư mục '{os.path.dirname(p)}'.")
    return real


# ---------------------------------------------------------------- backup + safe save
def _bdir(real: str) -> str:
    return os.path.join(BACKUP_DIR, hashlib.sha1(_real(real).encode("utf-8")).hexdigest()[:16])


def backup(real: str) -> str | None:
    if not os.path.isfile(real):
        return None
    d = _bdir(real)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "path.txt"), "w", encoding="utf-8") as f:
        f.write(real)
    name = _dt.datetime.now().strftime("%Y%m%d-%H%M%S-%f") + os.path.splitext(real)[1]
    dst = os.path.join(d, name)
    shutil.copy2(real, dst)
    old = sorted(x for x in os.listdir(d) if x != "path.txt")
    for x in old[:-KEEP_BACKUPS]:
        try:
            os.remove(os.path.join(d, x))
        except OSError:
            pass
    return dst


def save(obj: Any, real: str, *, existed: bool) -> dict:
    """Save a docx/xlsx/pptx object: backup first, write a temp file next to it, then replace (never half a file)."""
    if existed:
        backup(real)
    fd, tmp = tempfile.mkstemp(prefix="~steve-", suffix=os.path.splitext(real)[1], dir=os.path.dirname(real))
    os.close(fd)
    try:
        obj.save(tmp)
        try:
            os.replace(tmp, real)
        except PermissionError:
            raise ToolError(f"Không ghi được '{os.path.basename(real)}': file đang mở trong Word/Excel/PowerPoint. "
                            "Nhờ người dùng đóng file rồi thử lại, hoặc dùng tham số output để lưu ra tên khác.") from None
    finally:
        if os.path.exists(tmp):
            try:
                os.remove(tmp)
            except OSError:
                pass
    return {"saved": real, "backup": existed}


def _target(path: str, output: str | None, exts: tuple[str, ...], overwrite: bool) -> tuple[str, str, bool]:
    """(source, destination, destination existed) for a tool that edits `path` and may save to `output`."""
    src = check_path(path, exts=exts, write=not output)
    if not output:
        return src, src, True
    dst = check_path(output, exts=exts, must_exist=False, write=True)
    ex = os.path.exists(dst)
    if ex and not overwrite and _real(dst) != _real(src):
        raise ToolError(f"'{output}' đã có. Đặt tên khác, hoặc overwrite=true nếu người dùng đồng ý ghi đè.")
    return src, dst, ex


def _new_target(path: str, exts: tuple[str, ...], overwrite: bool) -> tuple[str, bool]:
    dst = check_path(path, exts=exts, must_exist=False, write=True)
    ex = os.path.exists(dst)
    if ex and not overwrite:
        raise ToolError(f"'{path}' đã có. Đặt tên khác, hoặc overwrite=true nếu người dùng đồng ý ghi đè (có bản sao lưu).")
    return dst, ex


# ---------------------------------------------------------------- text replace across runs (keeps formatting)
def replace_in_runs(runs: list, find: str, repl: str, case: bool = True) -> int:
    if not find:
        return 0
    n, pos = 0, 0
    while True:
        texts = [r.text or "" for r in runs]
        full = "".join(texts)
        hay, needle = (full, find) if case else (full.lower(), find.lower())
        i = hay.find(needle, pos)
        if i < 0:
            return n
        j = i + len(find)
        start = 0
        first = True
        for r, t in zip(runs, texts):
            a, b = start, start + len(t)
            start = b
            if b <= i or a >= j:
                continue
            lo, hi = max(i, a) - a, min(j, b) - a
            if first:
                r.text = t[:lo] + repl + t[hi:]
                first = False
            else:
                r.text = t[hi:]
        n += 1
        pos = i + len(repl)


# ---------------------------------------------------------------- Excel formula safety
_BAD_FN = re.compile(r"\b(CALL|REGISTER(?:\.ID)?|EXEC|WEBSERVICE|RTD|FOPEN|FWRITE|FWRITELN|DDE|DDEEXECUTE|SHELL)\s*\(", re.I)
_DDE = re.compile(r"[A-Za-z0-9_.]+\|'?[^!]*'?!")


def check_cell_value(v: Any) -> Any:
    if isinstance(v, str) and v.startswith("=") and len(v) > 1:   # openpyxl writes such a string as a formula
        if _BAD_FN.search(v) or _DDE.search(v) or "\\\\" in v or re.search(r"https?://|file:", v, re.I) or re.search(r"\[[^\]]+\.(xl|cs)", v, re.I):
            raise ToolError(f"Công thức '{v[:60]}' gọi chương trình, mạng hoặc file khác: không được ghi.")
    return v


def _cell(v: Any) -> Any:
    if isinstance(v, (_dt.datetime, _dt.date, _dt.time)):
        return v.isoformat()
    if isinstance(v, float) and v.is_integer() and abs(v) < 1e15:
        return int(v)
    return v


# ---------------------------------------------------------------- readers used by read_document
def _docx_text(path: str) -> str:
    import docx
    d = docx.Document(path)
    out = []
    body = d.element.body
    from docx.table import Table
    from docx.text.paragraph import Paragraph
    for el in body.iterchildren():
        tag = el.tag.rsplit("}", 1)[-1]
        if tag == "p":
            out.append(Paragraph(el, d).text)
        elif tag == "tbl":
            for row in Table(el, d).rows:
                out.append(" | ".join(c.text.replace("\n", " ") for c in row.cells))
    return "\n".join(out)


def _xlsx_text(path: str) -> str:
    import openpyxl
    wb = openpyxl.load_workbook(path, read_only=True, data_only=True)
    out = []
    try:
        for ws in wb.worksheets:
            out.append(f"## Sheet: {ws.title}")
            for row in ws.iter_rows(values_only=True):
                if any(v is not None for v in row):
                    out.append("\t".join("" if v is None else str(_cell(v)) for v in row))
    finally:
        wb.close()
    return "\n".join(out)


def _pptx_text(path: str) -> str:
    import pptx
    p = pptx.Presentation(path)
    out = []
    for i, s in enumerate(p.slides, 1):
        out.append(f"## Slide {i}")
        for sh in s.shapes:
            if sh.has_text_frame and sh.text_frame.text.strip():
                out.append(sh.text_frame.text)
            if getattr(sh, "has_table", False) and sh.has_table:
                for r in sh.table.rows:
                    out.append(" | ".join(c.text for c in r.cells))
        if s.has_notes_slide and s.notes_slide.notes_text_frame.text.strip():
            out.append("[Ghi chú] " + s.notes_slide.notes_text_frame.text)
    return "\n".join(out)


def _pdf_pages(path: str) -> int:
    import pypdfium2 as pdfium
    d = pdfium.PdfDocument(path)
    try:
        return len(d)
    finally:
        d.close()


def _pdf_text(path: str, first: int, count: int) -> str:
    from pdfminer.high_level import extract_text
    return extract_text(path, page_numbers=list(range(first, first + count)))


# ---------------------------------------------------------------- folder dialog (the PERSON picks)
_PICK_PS = r"""
Add-Type -AssemblyName System.Windows.Forms
$o = New-Object System.Windows.Forms.Form; $o.TopMost = $true; $o.ShowInTaskbar = $false; $o.Opacity = 0
$o.StartPosition = 'CenterScreen'; $o.Show(); $o.Activate()
$d = New-Object System.Windows.Forms.FolderBrowserDialog
$d.Description = 'Steve AI Connect: chọn thư mục cho phép trợ lý AI đọc và sửa file Word, Excel, PowerPoint'
$d.ShowNewFolderButton = $false
if ($d.ShowDialog($o) -eq 'OK') { [Console]::OutputEncoding = [Text.Encoding]::UTF8; [Console]::Out.Write($d.SelectedPath) }
$o.Close()
"""


def _pick_folder() -> str | None:
    r = subprocess.run(["powershell", "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-Command", _PICK_PS],
                       capture_output=True, timeout=600, creationflags=0x08000000)
    s = r.stdout.decode("utf-8", "replace").strip()
    return s or None


# ================================================================ server
Path = Annotated[str, Field(description="Đường dẫn đầy đủ của file")]
Out = Annotated[str | None, Field(description="Lưu kết quả ra file này (giữ nguyên file gốc). Bỏ trống = sửa thẳng file gốc (có sao lưu)")]
Over = Annotated[bool, Field(description="Cho ghi đè file đã có (chỉ khi người dùng đồng ý)")]
Blocks = Annotated[list[dict], Field(description=(
    "Danh sách khối theo thứ tự. Mỗi khối: {type: heading|paragraph|bullets|numbered|table|page_break|image, ...}. "
    "heading: text, level (0-9). paragraph: text, bold, italic, underline, size (pt), color (RRGGBB), font, align (left|center|right|justify), style. "
    "bullets/numbered: items [chuỗi]. table: rows [[ô,...],...], header (dòng đầu in đậm, mặc định true). "
    "image: path (ảnh trong thư mục được phép), width_cm, align, caption."))]
Sheet = Annotated[str | None, Field(description="Tên sheet. Bỏ trống = sheet đang chọn")]
Slides = Annotated[list[dict], Field(description=(
    "Danh sách slide: {layout: title|content|section|two|title_only|blank (hoặc tên layout của file mẫu), title, subtitle, "
    "bullets: [chuỗi hoặc {text, level}], right_bullets (layout two), table: [[ô,...],...], table_top_cm, table_font, "
    "image: {path, width_cm, left_cm, top_cm} (ảnh trong thư mục được phép), notes: lời thuyết trình}"))]


def build_office() -> FastMCP:
    mcp = FastMCP("steve-office", instructions=INSTRUCTIONS)
    ro = ToolAnnotations(readOnlyHint=True, destructiveHint=False, idempotentHint=True, openWorldHint=False)
    wr = ToolAnnotations(readOnlyHint=False, destructiveHint=False, openWorldHint=False)
    de = ToolAnnotations(readOnlyHint=False, destructiveHint=True, openWorldHint=False)

    def guard(fn):
        """Unexpected errors: kept in errors.log, told to the AI in one line."""
        import functools

        @functools.wraps(fn)
        def w(*a, **k):
            try:
                return fn(*a, **k)
            except ToolError:
                raise
            except PermissionError as e:
                raise ToolError(f"Không có quyền truy cập file (có thể đang mở trong Office): {e}") from None
            except Exception as e:  # noqa: BLE001
                errlog.record("office." + fn.__name__, e)
                raise ToolError(f"{type(e).__name__}: {e}") from None
        return w

    # ------------------------------------------------------------ common
    @mcp.tool(annotations=ro)
    @guard
    def office_info() -> dict:
        """Bắt đầu từ đây: các thư mục được phép, thư viện dùng, máy có cài Microsoft Office không."""
        import docx
        import openpyxl
        import pptx
        apps = {}
        try:
            import winreg
            for exe, name in (("WINWORD.EXE", "Word"), ("EXCEL.EXE", "Excel"), ("POWERPNT.EXE", "PowerPoint")):
                for hive in (winreg.HKEY_LOCAL_MACHINE, winreg.HKEY_CURRENT_USER):
                    try:
                        with winreg.OpenKey(hive, rf"Software\Microsoft\Windows\CurrentVersion\App Paths\{exe}") as k:
                            apps[name] = winreg.QueryValueEx(k, "")[0]
                            break
                    except OSError:
                        pass
        except ImportError:
            pass
        return {"allowed_folders": allowed_folders(), "office_installed": apps or "không có (vẫn làm được với file)",
                "libraries": {"python-docx": docx.__version__ if hasattr(docx, "__version__") else "?",
                              "openpyxl": openpyxl.__version__, "python-pptx": pptx.__version__},
                "backup_folder": BACKUP_DIR}

    @mcp.tool(annotations=wr)
    @guard
    def allow_folder(action: Annotated[str, Field(description="add = mở hộp thoại cho NGƯỜI DÙNG chọn thư mục; remove = bỏ một thư mục đã thêm; list")] = "add",
                     folder: Annotated[str | None, Field(description="Thư mục cần bỏ (action=remove)")] = None) -> dict:
        """Thêm thư mục được phép làm việc. Hiện hộp thoại chọn thư mục trên màn hình: chỉ người dùng chọn được, AI không tự thêm.
        Nói với người dùng trước khi gọi: 'Tôi mở hộp thoại, anh/chị chọn thư mục chứa file'."""
        saved = _saved_folders()
        if action == "list":
            return {"added_by_user": saved, "allowed_folders": allowed_folders()}
        if action == "remove":
            keep = [x for x in saved if _real(x) != _real(folder or "")]
            if len(keep) == len(saved):
                raise ToolError("Thư mục này không nằm trong danh sách người dùng đã thêm.")
            os.makedirs(HOME, exist_ok=True)
            with open(FOLDERS_FILE, "w", encoding="utf-8") as f:
                json.dump(keep, f, ensure_ascii=False, indent=1)
            return {"removed": folder, "allowed_folders": allowed_folders()}
        if action != "add":
            raise ToolError("action là add, remove hoặc list.")
        picked = _pick_folder()
        if not picked:
            return {"added": None, "note": "Người dùng đã bấm Hủy."}
        if picked.startswith(("\\\\", "//")):
            raise ToolError("Không cho phép thư mục trên mạng. Chép file về máy.")
        why = _forbidden_root(picked)
        if why:
            raise ToolError(f"Không cho phép {why} ({picked}). Chọn thư mục dự án cụ thể hơn.")
        if all(_real(x) != _real(picked) for x in saved):
            saved.append(picked)
            os.makedirs(HOME, exist_ok=True)
            with open(FOLDERS_FILE, "w", encoding="utf-8") as f:
                json.dump(saved, f, ensure_ascii=False, indent=1)
        return {"added": picked, "allowed_folders": allowed_folders()}

    @mcp.tool(annotations=ro)
    @guard
    def list_files(folder: Annotated[str, Field(description="Thư mục (đường dẫn đầy đủ)")],
                   pattern: Annotated[str, Field(description="Mẫu tên, ví dụ *.xlsx hoặc *bao cao*")] = "*",
                   recursive: bool = False, limit: int = 200) -> dict:
        """Liệt kê file Word, Excel, PowerPoint, PDF, CSV... trong một thư mục được phép (kèm cỡ, ngày sửa)."""
        if folder.startswith(("\\\\", "//")):
            raise ToolError("Không làm việc với đường mạng.")
        real = os.path.realpath(os.path.expandvars(os.path.expanduser(folder)))
        if not os.path.isdir(real):
            raise ToolError(f"Không có thư mục '{folder}'.")
        rn = _real(real)
        if not any(rn == _real(r) or rn.startswith(_real(r) + "\\") for r in allowed_folders()):
            raise ToolError("Thư mục nằm ngoài các thư mục được phép: nhờ người dùng gọi allow_folder.")
        files = glob.iglob(os.path.join(glob.escape(real), "**", "*") if recursive else os.path.join(glob.escape(real), "*"), recursive=recursive)
        out = []
        for f in files:
            if len(out) >= limit:
                break
            b = os.path.basename(f)
            if b.startswith(("~$", "~steve-")) or not os.path.isfile(f) or os.path.splitext(b)[1].lower() not in READABLE + IMAGES:
                continue
            if not fnmatch.fnmatch(b.lower(), pattern.lower()):
                continue
            st = os.stat(f)
            out.append({"path": f, "size_kb": round(st.st_size / 1024, 1), "modified": _dt.datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M")})
        return {"folder": real, "files": out, "truncated": len(out) >= limit}

    @mcp.tool(annotations=ro)
    @guard
    def read_document(path: Path,
                      offset: Annotated[int, Field(description="Ký tự bắt đầu (PDF: trang bắt đầu, từ 0)")] = 0,
                      limit: Annotated[int, Field(description="Số ký tự (PDF: số trang)")] = 20000) -> dict:
        """Đọc chữ của file .docx/.xlsx/.pptx/.pdf/.txt/.csv/.md (cả file macro, chỉ đọc). File dài: đọc tiếp bằng next_offset."""
        real = check_path(path, exts=READABLE)
        ext = os.path.splitext(real)[1].lower()
        if ext == ".pdf":
            n = _pdf_pages(real)
            count = max(1, min(limit if limit < 1000 else 10, 50))
            first = max(0, offset)
            txt = _pdf_text(real, first, min(count, max(0, n - first)))
            nxt = first + count if first + count < n else None
            return {"path": real, "pages": n, "from_page": first + 1, "text": txt, "next_offset": nxt,
                    "note": "Không ra chữ: PDF dạng ảnh quét." if not txt.strip() else None}
        if ext in (".docx", ".docm"):
            txt = _docx_text(real)
        elif ext in (".xlsx", ".xlsm"):
            txt = _xlsx_text(real)
        elif ext in (".pptx", ".pptm"):
            txt = _pptx_text(real)
        else:
            raw = open(real, "rb").read()
            for enc in ("utf-8-sig", "cp1258", "latin-1"):
                try:
                    txt = raw.decode(enc)
                    break
                except UnicodeDecodeError:
                    continue
        limit = max(1000, min(limit, 100000))
        part = txt[offset:offset + limit]
        return {"path": real, "chars": len(txt), "text": part, "next_offset": offset + limit if offset + limit < len(txt) else None}

    @mcp.tool(annotations=wr)
    @guard
    def open_file(path: Path) -> dict:
        """Mở file bằng phần mềm mặc định của máy (Word, Excel, PowerPoint, WPS...) để người dùng xem. Không mở file macro hay chương trình."""
        real = check_path(path, exts=OPENABLE)
        os.startfile(real)   # noqa: S606 - only document / image extensions above
        return {"opened": real}

    @mcp.tool(annotations=de)
    @guard
    def restore_backup(path: Path, list_only: Annotated[bool, Field(description="Chỉ xem danh sách bản sao lưu")] = False) -> dict:
        """Hoàn tác lần sửa gần nhất của một file: chép bản sao lưu mới nhất đè lên file (bản hiện tại lại được sao lưu)."""
        real = check_path(path, exts=WORD + EXCEL + PPT, must_exist=False)
        d = _bdir(real)
        items = sorted(x for x in os.listdir(d) if x != "path.txt") if os.path.isdir(d) else []
        if list_only:
            return {"path": real, "backups": [os.path.join(d, x) for x in reversed(items)]}
        if not items:
            raise ToolError("File này chưa có bản sao lưu nào.")
        last = os.path.join(d, items[-1])
        cur = None
        if os.path.isfile(real):
            fd, cur = tempfile.mkstemp(dir=d)
            os.close(fd)
            shutil.copy2(real, cur)
        try:
            shutil.copy2(last, real)
        except PermissionError:
            raise ToolError("File đang mở trong Office: nhờ người dùng đóng file rồi thử lại.") from None
        os.remove(last)
        if cur:   # keep what was replaced, so the restore itself can be undone
            os.replace(cur, os.path.join(d, _dt.datetime.now().strftime("%Y%m%d-%H%M%S-%f") + "-truoc-hoan-tac" + os.path.splitext(real)[1]))
        return {"restored": real, "from": items[-1], "backups_left": len(items) - 1}

    # ------------------------------------------------------------ Word
    def _word_blocks(d, blocks: list[dict], anchor=None) -> int:
        """Append blocks to document d (after paragraph element `anchor` if given). Returns blocks written."""
        from docx.enum.text import WD_ALIGN_PARAGRAPH
        from docx.shared import Cm, Pt, RGBColor
        align = {"left": WD_ALIGN_PARAGRAPH.LEFT, "center": WD_ALIGN_PARAGRAPH.CENTER, "right": WD_ALIGN_PARAGRAPH.RIGHT,
                 "justify": WD_ALIGN_PARAGRAPH.JUSTIFY}
        styles = {s.name for s in d.styles}
        n = 0

        def place(el):
            nonlocal anchor
            if anchor is not None:
                anchor.addnext(el)
                anchor = el

        def para(text, style=None, b=None):
            p = d.add_paragraph(style=style if style in styles else None)
            r = p.add_run(str(text))
            if b:
                if b.get("bold"):
                    r.bold = True
                if b.get("italic"):
                    r.italic = True
                if b.get("underline"):
                    r.underline = True
                if b.get("size"):
                    r.font.size = Pt(float(b["size"]))
                if b.get("color"):
                    r.font.color.rgb = RGBColor.from_string(str(b["color"]).lstrip("#")[:6])
                if b.get("font"):
                    r.font.name = b["font"]
                if b.get("align") in align:
                    p.alignment = align[b["align"]]
            place(p._p)
            return p

        for b in blocks:
            t = (b.get("type") or "paragraph").lower()
            if t == "heading":
                h = d.add_heading(str(b.get("text", "")), level=max(0, min(int(b.get("level", 1)), 9)))
                if b.get("align") in align:
                    h.alignment = align[b["align"]]
                place(h._p)
            elif t == "paragraph":
                para(b.get("text", ""), b.get("style"), b)
            elif t in ("bullets", "numbered"):
                st = "List Bullet" if t == "bullets" else "List Number"
                for i, it in enumerate(b.get("items") or []):
                    if st in styles:
                        para(it, st)
                    else:
                        para(("• " if t == "bullets" else f"{i + 1}. ") + str(it))
            elif t == "table":
                rows = b.get("rows") or []
                if not rows:
                    continue
                nc = max(len(r) for r in rows)
                tb = d.add_table(rows=len(rows), cols=nc)
                if "Table Grid" in styles:
                    tb.style = d.styles["Table Grid"]
                for i, r in enumerate(rows):
                    for j in range(nc):
                        c = tb.cell(i, j)
                        c.text = "" if j >= len(r) or r[j] is None else str(r[j])
                        if i == 0 and b.get("header", True):
                            for rr in c.paragraphs[0].runs:
                                rr.bold = True
                place(tb._tbl)
            elif t == "page_break":
                p = d.add_paragraph()
                from docx.enum.text import WD_BREAK
                p.add_run().add_break(WD_BREAK.PAGE)
                place(p._p)
            elif t == "image":
                img = check_path(b.get("path", ""), exts=IMAGES)
                p = d.add_paragraph()
                p.add_run().add_picture(img, width=Cm(float(b.get("width_cm", 15))))
                if b.get("align") in align:
                    p.alignment = align[b["align"]]
                place(p._p)
                if b.get("caption"):
                    para(b["caption"], "Caption", {"italic": True, "align": b.get("align", "center")})
            else:
                raise ToolError(f"Khối '{t}' không có. Dùng heading, paragraph, bullets, numbered, table, page_break, image.")
            n += 1
        return n

    @mcp.tool(annotations=ro)
    @guard
    def word_read(path: Path, start: int = 0, limit: int = 400) -> dict:
        """Đọc cấu trúc file Word: từng đoạn (số thứ tự, kiểu, chữ) và bảng (số thứ tự, các ô). Số thứ tự dùng cho word_add (after), word_delete, word_table."""
        import docx
        real = check_path(path, exts=WORD + (".docm",))
        d = docx.Document(real)
        paras = [{"i": i, "style": p.style.name if p.style is not None else "", "text": p.text}
                 for i, p in enumerate(d.paragraphs)]
        tables = []
        for ti, t in enumerate(d.tables):
            rows = [[c.text for c in r.cells] for r in t.rows[:200]]
            tables.append({"table": ti, "rows": len(t.rows), "cols": len(t.columns), "cells": rows})
        s = d.sections[0] if d.sections else None
        return {"path": real, "paragraphs_total": len(paras), "paragraphs": paras[start:start + limit],
                "next_start": start + limit if start + limit < len(paras) else None, "tables": tables,
                "page": {"width_cm": round(s.page_width.cm, 1), "height_cm": round(s.page_height.cm, 1)} if s and s.page_width else None,
                "core": {"title": d.core_properties.title, "author": d.core_properties.author}}

    @mcp.tool(annotations=wr)
    @guard
    def word_create(path: Path, blocks: Blocks,
                    template: Annotated[str | None, Field(description="File .docx mẫu (lấy kiểu chữ, lề, header/footer); nội dung mẫu được giữ")] = None,
                    overwrite: Over = False) -> dict:
        """Tạo file Word mới từ các khối (tiêu đề, đoạn, gạch đầu dòng, bảng, ảnh, ngắt trang)."""
        import docx
        dst, ex = _new_target(path, WORD, overwrite)
        d = docx.Document(check_path(template, exts=WORD) if template else None)
        n = _word_blocks(d, blocks)
        r = save(d, dst, existed=ex)
        r["blocks"] = n
        return r

    @mcp.tool(annotations=wr)
    @guard
    def word_add(path: Path, blocks: Blocks,
                 after: Annotated[int | None, Field(description="Chèn sau đoạn số này (word_read). Bỏ trống = cuối văn bản")] = None,
                 output: Out = None, overwrite: Over = False) -> dict:
        """Thêm nội dung vào file Word có sẵn: cuối văn bản hoặc sau một đoạn."""
        import docx
        src, dst, ex = _target(path, output, WORD, overwrite)
        d = docx.Document(src)
        anchor = None
        if after is not None:
            ps = d.paragraphs
            if not 0 <= after < len(ps):
                raise ToolError(f"Không có đoạn số {after} (có {len(ps)} đoạn).")
            anchor = ps[after]._p
        n = _word_blocks(d, blocks, anchor)
        r = save(d, dst, existed=ex)
        r["blocks"] = n
        return r

    @mcp.tool(annotations=wr)
    @guard
    def word_replace(path: Path,
                     replacements: Annotated[dict[str, str], Field(description="{chữ cần tìm: chữ thay}. Mẫu điền: {'{{ten_du_an}}': 'Cầu X'}")],
                     match_case: bool = True, output: Out = None, overwrite: Over = False) -> dict:
        """Tìm và thay chữ trong file Word (thân bài, bảng, header, footer), giữ định dạng. Điền mẫu: dùng output để giữ file mẫu."""
        import docx
        src, dst, ex = _target(path, output, WORD, overwrite)
        d = docx.Document(src)

        def paras_of(container):
            for p in container.paragraphs:
                yield p
            for t in getattr(container, "tables", []):
                for row in t.rows:
                    for c in row.cells:
                        yield from paras_of(c)

        conts = [d]
        for s in d.sections:
            for hf in (s.header, s.footer, s.first_page_header, s.first_page_footer, s.even_page_header, s.even_page_footer):
                try:
                    if not hf.is_linked_to_previous:
                        conts.append(hf)
                except Exception:  # noqa: BLE001
                    pass
        counts = {k: 0 for k in replacements}
        seen = set()
        for c in conts:
            for p in paras_of(c):
                if id(p._p) in seen:
                    continue
                seen.add(id(p._p))
                for k, v in replacements.items():
                    counts[k] += replace_in_runs(p.runs, k, "" if v is None else str(v), match_case)
        if not any(counts.values()):
            return {"replaced": counts, "saved": None, "note": "Không tìm thấy chữ nào: file không đổi."}
        r = save(d, dst, existed=ex)
        r["replaced"] = counts
        return r

    @mcp.tool(annotations=wr)
    @guard
    def word_table(path: Path, table: Annotated[int, Field(description="Số thứ tự bảng (word_read)")],
                   cells: Annotated[list[dict] | None, Field(description="[{row, col, text}] (từ 0)")] = None,
                   add_rows: Annotated[list[list] | None, Field(description="Thêm dòng cuối bảng: [[ô,...],...]")] = None,
                   output: Out = None, overwrite: Over = False) -> dict:
        """Sửa ô hoặc thêm dòng vào một bảng có sẵn trong file Word."""
        import docx
        src, dst, ex = _target(path, output, WORD, overwrite)
        d = docx.Document(src)
        if not 0 <= table < len(d.tables):
            raise ToolError(f"Không có bảng số {table} (có {len(d.tables)} bảng).")
        t = d.tables[table]
        for c in cells or []:
            t.cell(int(c["row"]), int(c["col"])).text = "" if c.get("text") is None else str(c["text"])
        for r in add_rows or []:
            cs = t.add_row().cells
            for j, v in enumerate(r[:len(cs)]):
                cs[j].text = "" if v is None else str(v)
        res = save(d, dst, existed=ex)
        res["rows"] = len(t.rows)
        return res

    @mcp.tool(annotations=de)
    @guard
    def word_delete(path: Path, paragraphs: Annotated[list[int] | None, Field(description="Số thứ tự các đoạn cần xoá (word_read)")] = None,
                    tables: Annotated[list[int] | None, Field(description="Số thứ tự các bảng cần xoá")] = None,
                    output: Out = None, overwrite: Over = False) -> dict:
        """Xoá đoạn hoặc bảng khỏi file Word (có bản sao lưu; restore_backup để hoàn tác). Hỏi người dùng trước khi xoá."""
        import docx
        src, dst, ex = _target(path, output, WORD, overwrite)
        d = docx.Document(src)
        ps, ts = d.paragraphs, d.tables
        paragraphs, tables = paragraphs or [], tables or []
        bad = [i for i in paragraphs if not 0 <= i < len(ps)] + [i for i in tables if not 0 <= i < len(ts)]
        if bad:
            raise ToolError(f"Không có số thứ tự {bad}.")
        for el in [ps[i]._p for i in set(paragraphs)] + [ts[i]._tbl for i in set(tables)]:
            el.getparent().remove(el)
        r = save(d, dst, existed=ex)
        r["deleted"] = {"paragraphs": sorted(set(paragraphs)), "tables": sorted(set(tables))}
        return r

    # ------------------------------------------------------------ Excel
    def _wb(real: str, data_only: bool = False):
        import openpyxl
        return openpyxl.load_workbook(real, data_only=data_only, keep_vba=False, keep_links=False)

    def _ws(wb, sheet: str | None):
        if not sheet:
            return wb.active
        if sheet not in wb.sheetnames:
            raise ToolError(f"Không có sheet '{sheet}' (có: {', '.join(wb.sheetnames)}).")
        return wb[sheet]

    @mcp.tool(annotations=ro)
    @guard
    def excel_info(path: Path) -> dict:
        """Các sheet của file Excel: tên, vùng có dữ liệu, số dòng/cột, ô cố định, tên vùng (defined names)."""
        real = check_path(path, exts=EXCEL + (".xlsm",))
        wb = _wb(real)
        sheets = [{"name": ws.title, "range": ws.dimensions, "rows": ws.max_row, "cols": ws.max_column,
                   "state": ws.sheet_state, "freeze": ws.freeze_panes, "merged": len(ws.merged_cells.ranges)} for ws in wb.worksheets]
        names = {}
        try:
            names = {n: str(v.attr_text) for n, v in wb.defined_names.items()}
        except Exception:  # noqa: BLE001
            pass
        return {"path": real, "active": wb.active.title if wb.active else None, "sheets": sheets, "defined_names": names}

    @mcp.tool(annotations=ro)
    @guard
    def excel_read(path: Path, sheet: Sheet = None,
                   range: Annotated[str | None, Field(description="Vùng ô, ví dụ A1:H50. Bỏ trống = vùng có dữ liệu (tối đa 2000 ô đầu)")] = None,  # noqa: A002
                   values: Annotated[str, Field(description="values = giá trị đã tính (lưu lần cuối trong Excel); formulas = công thức")] = "values") -> dict:
        """Đọc ô của một sheet Excel thành bảng 2 chiều (kèm địa chỉ ô đầu)."""
        from openpyxl.utils import get_column_letter, range_boundaries
        real = check_path(path, exts=EXCEL + (".xlsm",))
        wb = _wb(real, data_only=(values != "formulas"))
        ws = _ws(wb, sheet)
        rg = range or ws.dimensions
        c1, r1, c2, r2 = range_boundaries(rg if ":" in rg else f"{rg}:{rg}")
        c2, r2 = c2 or ws.max_column, r2 or ws.max_row
        cols = c2 - c1 + 1
        max_rows = max(1, (2000 if range is None else 20000) // max(1, cols))
        r2e = min(r2, r1 + max_rows - 1)
        rows = [[_cell(c.value) for c in row] for row in ws.iter_rows(min_row=r1, max_row=r2e, min_col=c1, max_col=c2)]
        empty_formula = values != "formulas" and any(v is None for row in rows for v in row)
        return {"sheet": ws.title, "from": f"{get_column_letter(c1)}{r1}", "to": f"{get_column_letter(c2)}{r2e}", "rows": rows,
                "more_rows": r2e < r2, "next_range": f"{get_column_letter(c1)}{r2e + 1}:{get_column_letter(c2)}{r2}" if r2e < r2 else None,
                "note": "Ô công thức chưa từng mở trong Excel thì giá trị là null: xem bằng values=formulas." if empty_formula else None}

    @mcp.tool(annotations=ro)
    @guard
    def excel_find(path: Path, text: str, sheet: Sheet = None, match_case: bool = False, limit: int = 200) -> dict:
        """Tìm ô có chứa chữ/số trong file Excel (mọi sheet hoặc một sheet). Trả địa chỉ ô và giá trị."""
        real = check_path(path, exts=EXCEL + (".xlsm",))
        wb = _wb(real, data_only=True)
        out = []
        needle = text if match_case else text.lower()
        for ws in ([_ws(wb, sheet)] if sheet else wb.worksheets):
            for row in ws.iter_rows():
                for c in row:
                    if c.value is None:
                        continue
                    s = str(c.value)
                    if needle in (s if match_case else s.lower()):
                        out.append({"sheet": ws.title, "cell": c.coordinate, "value": _cell(c.value)})
                        if len(out) >= limit:
                            return {"found": out, "truncated": True}
        return {"found": out, "truncated": False}

    @mcp.tool(annotations=wr)
    @guard
    def excel_write(path: Path, rows: Annotated[list[list], Field(description="Bảng 2 chiều [[...],...]. Chuỗi bắt đầu bằng = là công thức. null = để trống ô")],
                    start: Annotated[str, Field(description="Ô góc trên trái, ví dụ B3")] = "A1", sheet: Sheet = None,
                    create_sheet: Annotated[bool, Field(description="Tạo sheet nếu chưa có")] = True,
                    output: Out = None, overwrite: Over = False) -> dict:
        """Ghi giá trị hoặc công thức vào vùng ô của file Excel có sẵn (ô cũ trong vùng bị thay)."""
        from openpyxl.utils.cell import coordinate_from_string, column_index_from_string, get_column_letter
        src, dst, ex = _target(path, output, EXCEL, overwrite)
        wb = _wb(src)
        if sheet and sheet not in wb.sheetnames and create_sheet:
            ws = wb.create_sheet(sheet)
        else:
            ws = _ws(wb, sheet)
        col, r0 = coordinate_from_string(start.upper())
        c0 = column_index_from_string(col)
        n = 0
        for i, row in enumerate(rows):
            for j, v in enumerate(row):
                ws.cell(row=r0 + i, column=c0 + j, value=check_cell_value(v))
                n += 1
        res = save(wb, dst, existed=ex)
        last = f"{get_column_letter(c0 + max((len(r) for r in rows), default=1) - 1)}{r0 + max(len(rows), 1) - 1}"
        res.update({"sheet": ws.title, "range": f"{start.upper()}:{last}", "cells": n})
        return res

    @mcp.tool(annotations=wr)
    @guard
    def excel_append(path: Path, rows: Annotated[list[list], Field(description="Các dòng thêm vào cuối sheet")], sheet: Sheet = None,
                     output: Out = None, overwrite: Over = False) -> dict:
        """Thêm dòng vào cuối dữ liệu của một sheet Excel (ví dụ thêm hạng mục vào bảng khối lượng)."""
        src, dst, ex = _target(path, output, EXCEL, overwrite)
        wb = _wb(src)
        ws = _ws(wb, sheet)
        first = ws.max_row + 1 if ws.max_row > 1 or ws.cell(1, 1).value is not None else 1
        for r in rows:
            ws.append([check_cell_value(v) for v in r])
        res = save(wb, dst, existed=ex)
        res.update({"sheet": ws.title, "first_row": first, "rows_added": len(rows)})
        return res

    @mcp.tool(annotations=wr)
    @guard
    def excel_create(path: Path,
                     sheets: Annotated[list[dict], Field(description="[{name, rows: [[...]], header: true (in đậm dòng đầu, cố định), widths: {A: 20}}]")],
                     overwrite: Over = False) -> dict:
        """Tạo file Excel mới với một hoặc nhiều sheet và dữ liệu."""
        import openpyxl
        from openpyxl.styles import Font, PatternFill
        from openpyxl.utils import get_column_letter
        dst, ex = _new_target(path, EXCEL, overwrite)
        wb = openpyxl.Workbook()
        wb.remove(wb.active)
        for s in sheets or [{"name": "Sheet1", "rows": []}]:
            ws = wb.create_sheet(str(s.get("name") or f"Sheet{len(wb.sheetnames) + 1}")[:31])
            rows = s.get("rows") or []
            for r in rows:
                ws.append([check_cell_value(v) for v in r])
            if rows and s.get("header", True):
                for c in ws[1]:
                    c.font = Font(bold=True)
                    c.fill = PatternFill("solid", fgColor="DDEBF7")
                ws.freeze_panes = "A2"
            widths = s.get("widths") or {}
            if not widths and rows:
                for j in range(max(len(r) for r in rows)):
                    w = max((len(str(r[j])) for r in rows if j < len(r) and r[j] is not None), default=8)
                    ws.column_dimensions[get_column_letter(j + 1)].width = min(60, max(8, w + 2))
            for k, w in widths.items():
                ws.column_dimensions[str(k).upper()].width = float(w)
        res = save(wb, dst, existed=ex)
        res["sheets"] = wb.sheetnames
        return res

    @mcp.tool(annotations=wr)
    @guard
    def excel_sheet(path: Path, action: Annotated[str, Field(description="add | rename | copy | delete | activate")],
                    name: str, new_name: str | None = None, output: Out = None, overwrite: Over = False) -> dict:
        """Thêm, đổi tên, nhân bản, xoá hoặc chọn sheet. Xoá: hỏi người dùng trước."""
        src, dst, ex = _target(path, output, EXCEL, overwrite)
        wb = _wb(src)
        if action == "add":
            if name in wb.sheetnames:
                raise ToolError(f"Đã có sheet '{name}'.")
            wb.create_sheet(name[:31])
        else:
            ws = _ws(wb, name)
            if action == "rename":
                if not new_name:
                    raise ToolError("Thiếu new_name.")
                ws.title = new_name[:31]
            elif action == "copy":
                c = wb.copy_worksheet(ws)
                if new_name:
                    c.title = new_name[:31]
            elif action == "delete":
                if len(wb.sheetnames) == 1:
                    raise ToolError("Không xoá được sheet duy nhất.")
                wb.remove(ws)
            elif action == "activate":
                wb.active = wb.sheetnames.index(ws.title)
            else:
                raise ToolError("action là add, rename, copy, delete hoặc activate.")
        res = save(wb, dst, existed=ex)
        res["sheets"] = wb.sheetnames
        return res

    @mcp.tool(annotations=wr)
    @guard
    def excel_format(path: Path, range: Annotated[str, Field(description="Vùng ô, ví dụ A1:F1")], sheet: Sheet = None,  # noqa: A002
                     bold: bool | None = None, italic: bool | None = None, font_size: float | None = None,
                     font_color: Annotated[str | None, Field(description="RRGGBB")] = None,
                     fill: Annotated[str | None, Field(description="Màu nền RRGGBB")] = None,
                     number_format: Annotated[str | None, Field(description="Ví dụ #,##0.00 hoặc 0% hoặc dd/mm/yyyy")] = None,
                     align: Annotated[str | None, Field(description="left|center|right")] = None, wrap: bool | None = None,
                     border: Annotated[bool | None, Field(description="Kẻ khung mảnh quanh từng ô")] = None,
                     merge: bool = False,
                     col_widths: Annotated[dict[str, float] | None, Field(description="{A: 12, B: 30}")] = None,
                     freeze: Annotated[str | None, Field(description="Ô cố định, ví dụ A2 (cố định dòng 1)")] = None,
                     autofilter: bool = False, output: Out = None, overwrite: Over = False) -> dict:
        """Định dạng vùng ô Excel: chữ đậm/nghiêng, cỡ, màu, nền, định dạng số, căn lề, xuống dòng, khung, gộp ô, độ rộng cột, cố định dòng, bộ lọc."""
        from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
        src, dst, ex = _target(path, output, EXCEL, overwrite)
        wb = _wb(src)
        ws = _ws(wb, sheet)
        thin = Side(style="thin", color="808080")
        cells = ws[range]
        if not isinstance(cells, tuple):
            cells = ((cells,),)
        elif cells and not isinstance(cells[0], tuple):
            cells = (cells,)
        n = 0
        for row in cells:
            for c in row:
                if any(v is not None for v in (bold, italic, font_size, font_color)):
                    f = c.font.copy(bold=c.font.bold if bold is None else bold, italic=c.font.italic if italic is None else italic,
                                    size=c.font.size if font_size is None else font_size)
                    if font_color:
                        f = f.copy(color=font_color.lstrip("#")[:6])
                    c.font = f
                if fill:
                    c.fill = PatternFill("solid", fgColor=fill.lstrip("#")[:6])
                if number_format:
                    c.number_format = number_format
                if align or wrap is not None:
                    c.alignment = Alignment(horizontal=align or c.alignment.horizontal, vertical=c.alignment.vertical or "center",
                                            wrap_text=c.alignment.wrap_text if wrap is None else wrap)
                if border:
                    c.border = Border(left=thin, right=thin, top=thin, bottom=thin)
                n += 1
        if merge:
            ws.merge_cells(range)
        for k, w in (col_widths or {}).items():
            ws.column_dimensions[str(k).upper()].width = float(w)
        if freeze:
            ws.freeze_panes = freeze
        if autofilter:
            ws.auto_filter.ref = range
        res = save(wb, dst, existed=ex)
        res.update({"sheet": ws.title, "cells": n})
        return res

    # ------------------------------------------------------------ PowerPoint
    def _layout(prs, name: str | None):
        want = (name or "content").lower()
        alias = {"title": ["title slide"], "content": ["title and content"], "section": ["section header"],
                 "two": ["two content"], "title_only": ["title only"], "blank": ["blank"]}
        idx = {"title": 0, "content": 1, "section": 2, "two": 3, "title_only": 5, "blank": 6}
        ls = list(prs.slide_layouts)
        for nm in alias.get(want, [want]):
            for l in ls:
                if l.name.lower() == nm:
                    return l
        for l in ls:
            if want in l.name.lower():
                return l
        i = idx.get(want, 1)
        return ls[i] if i < len(ls) else ls[-1]

    def _ppt_slides(prs, slides: list[dict]) -> int:
        from pptx.util import Cm, Pt
        n = 0
        for s in slides:
            sl = prs.slides.add_slide(_layout(prs, s.get("layout")))
            if s.get("title") is not None and sl.shapes.title is not None:
                sl.shapes.title.text = str(s["title"])
            body = [p for p in sl.placeholders if p.placeholder_format.idx != 0]
            if s.get("subtitle") and body:
                body[0].text = str(s["subtitle"])
                body = body[1:]
            bl = s.get("bullets")
            if bl:
                if body:
                    tf = body[0].text_frame
                    tf.clear()
                    for k, it in enumerate(bl):
                        txt, lvl = (it.get("text", ""), int(it.get("level", 0))) if isinstance(it, dict) else (str(it), 0)
                        p = tf.paragraphs[0] if k == 0 else tf.add_paragraph()
                        p.text = txt
                        p.level = max(0, min(lvl, 8))
                    body = body[1:]
                else:
                    tb = sl.shapes.add_textbox(Cm(2), Cm(4), prs.slide_width - Cm(4), Cm(10)).text_frame
                    tb.word_wrap = True
                    for k, it in enumerate(bl):
                        p = tb.paragraphs[0] if k == 0 else tb.add_paragraph()
                        p.text = "• " + (it.get("text", "") if isinstance(it, dict) else str(it))
                        p.font.size = Pt(20)
            if s.get("right_bullets") and body:
                tf = body[0].text_frame
                tf.clear()
                for k, it in enumerate(s["right_bullets"]):
                    (tf.paragraphs[0] if k == 0 else tf.add_paragraph()).text = str(it)
                body = body[1:]
            # placeholders left empty would show "Click to add text" in PowerPoint: remove them
            for p in body:
                if not p.has_text_frame or not p.text_frame.text.strip():
                    p._element.getparent().remove(p._element)
            if s.get("table"):
                rows = s["table"]
                nc = max(len(r) for r in rows)
                top = Cm(float(s.get("table_top_cm", 4.5)))
                gs = sl.shapes.add_table(len(rows), nc, Cm(1.5), top, prs.slide_width - Cm(3), Cm(0.9) * len(rows))
                for i, r in enumerate(rows):
                    for j in range(nc):
                        cell = gs.table.cell(i, j)
                        cell.text = "" if j >= len(r) or r[j] is None else str(r[j])
                        for p in cell.text_frame.paragraphs:
                            p.font.size = Pt(float(s.get("table_font", 14)))
            if s.get("image"):
                im = s["image"] if isinstance(s["image"], dict) else {"path": s["image"]}
                img = check_path(im.get("path", ""), exts=IMAGES)
                w = Cm(float(im["width_cm"])) if im.get("width_cm") else None
                left = Cm(float(im.get("left_cm", 0))) if "left_cm" in im else None
                top = Cm(float(im.get("top_cm", 4)))
                pic = sl.shapes.add_picture(img, left or 0, top, width=w)
                if left is None:   # centred
                    pic.left = int((prs.slide_width - pic.width) / 2)
                if pic.top + pic.height > prs.slide_height:   # too tall: fit the slide
                    k = (prs.slide_height - pic.top - Cm(0.5)) / pic.height
                    pic.width, pic.height = int(pic.width * k), int(pic.height * k)
                    if left is None:
                        pic.left = int((prs.slide_width - pic.width) / 2)
            if s.get("notes"):
                sl.notes_slide.notes_text_frame.text = str(s["notes"])
            n += 1
        return n

    @mcp.tool(annotations=ro)
    @guard
    def ppt_read(path: Path) -> dict:
        """Đọc file PowerPoint: từng slide (layout, tiêu đề, chữ trong từng khung kèm số khung, bảng, ghi chú), cỡ slide, các layout có trong file."""
        import pptx
        real = check_path(path, exts=PPT + (".pptm",))
        prs = pptx.Presentation(real)
        slides = []
        for i, s in enumerate(prs.slides):
            shapes = []
            for k, sh in enumerate(s.shapes):
                d: dict[str, Any] = {"shape": k, "name": sh.name, "type": str(sh.shape_type).split(".")[-1].split(" ")[0] if sh.shape_type else "?"}
                if sh.has_text_frame and sh.text_frame.text.strip():
                    d["text"] = sh.text_frame.text
                if getattr(sh, "has_table", False) and sh.has_table:
                    d["table"] = [[c.text for c in r.cells] for r in sh.table.rows]
                if len(d) > 3 or d["type"] in ("PICTURE", "CHART"):
                    shapes.append(d)
            slides.append({"slide": i, "layout": s.slide_layout.name,
                           "title": s.shapes.title.text if s.shapes.title is not None else None, "shapes": shapes,
                           "notes": s.notes_slide.notes_text_frame.text if s.has_notes_slide else ""})
        return {"path": real, "size_cm": [round(prs.slide_width / 360000, 2), round(prs.slide_height / 360000, 2)],
                "layouts": [l.name for l in prs.slide_layouts], "slides": slides}

    @mcp.tool(annotations=wr)
    @guard
    def ppt_create(path: Path, slides: Slides,
                   template: Annotated[str | None, Field(description="File .pptx mẫu của công ty (lấy theme, layout); slide trong mẫu được giữ")] = None,
                   widescreen: Annotated[bool, Field(description="16:9 (khi không có mẫu)")] = True, overwrite: Over = False) -> dict:
        """Tạo bài trình chiếu PowerPoint mới: tiêu đề, gạch đầu dòng, bảng, ảnh, ghi chú thuyết trình."""
        import pptx
        from pptx.util import Cm
        dst, ex = _new_target(path, PPT, overwrite)
        prs = pptx.Presentation(check_path(template, exts=PPT) if template else None)
        if not template and widescreen:
            prs.slide_width, prs.slide_height = Cm(33.867), Cm(19.05)
        n = _ppt_slides(prs, slides)
        r = save(prs, dst, existed=ex)
        r["slides"] = len(prs.slides)
        r["added"] = n
        return r

    @mcp.tool(annotations=wr)
    @guard
    def ppt_add(path: Path, slides: Slides,
                at: Annotated[int | None, Field(description="Đặt các slide mới ở vị trí này (từ 0). Bỏ trống = cuối")] = None,
                output: Out = None, overwrite: Over = False) -> dict:
        """Thêm slide vào file PowerPoint có sẵn (dùng layout của chính file đó)."""
        import pptx
        src, dst, ex = _target(path, output, PPT, overwrite)
        prs = pptx.Presentation(src)
        before = len(prs.slides)
        n = _ppt_slides(prs, slides)
        if at is not None and 0 <= at < before:
            lst = prs.slides._sldIdLst
            new = list(lst)[before:]
            for k, el in enumerate(new):
                lst.remove(el)
                lst.insert(at + k, el)
        r = save(prs, dst, existed=ex)
        r.update({"slides": len(prs.slides), "added": n})
        return r

    @mcp.tool(annotations=wr)
    @guard
    def ppt_replace(path: Path, replacements: Annotated[dict[str, str], Field(description="{chữ cần tìm: chữ thay}")],
                    match_case: bool = True, notes: Annotated[bool, Field(description="Thay cả trong ghi chú")] = True,
                    output: Out = None, overwrite: Over = False) -> dict:
        """Tìm và thay chữ trong mọi slide (khung chữ, bảng, nhóm hình, ghi chú), giữ định dạng."""
        import pptx
        from pptx.enum.shapes import MSO_SHAPE_TYPE
        src, dst, ex = _target(path, output, PPT, overwrite)
        prs = pptx.Presentation(src)
        counts = {k: 0 for k in replacements}

        def frames(shapes):
            for sh in shapes:
                if sh.shape_type == MSO_SHAPE_TYPE.GROUP:
                    yield from frames(sh.shapes)
                    continue
                if sh.has_text_frame:
                    yield sh.text_frame
                if getattr(sh, "has_table", False) and sh.has_table:
                    for r in sh.table.rows:
                        for c in r.cells:
                            yield c.text_frame

        for s in prs.slides:
            tfs = list(frames(s.shapes))
            if notes and s.has_notes_slide:
                tfs.append(s.notes_slide.notes_text_frame)
            for tf in tfs:
                for p in tf.paragraphs:
                    for k, v in replacements.items():
                        counts[k] += replace_in_runs(list(p.runs), k, "" if v is None else str(v), match_case)
        if not any(counts.values()):
            return {"replaced": counts, "saved": None, "note": "Không tìm thấy chữ nào: file không đổi."}
        r = save(prs, dst, existed=ex)
        r["replaced"] = counts
        return r

    @mcp.tool(annotations=wr)
    @guard
    def ppt_set_text(path: Path, slide: Annotated[int, Field(description="Số slide (từ 0, theo ppt_read)")],
                     shape: Annotated[int, Field(description="Số khung (shape) theo ppt_read")],
                     text: Annotated[str | list[str], Field(description="Chữ mới; danh sách = mỗi phần tử một dòng")],
                     notes: Annotated[str | None, Field(description="Thay luôn ghi chú của slide")] = None,
                     output: Out = None, overwrite: Over = False) -> dict:
        """Thay toàn bộ chữ của một khung trên một slide (giữ kiểu chữ của dòng đầu)."""
        import pptx
        src, dst, ex = _target(path, output, PPT, overwrite)
        prs = pptx.Presentation(src)
        if not 0 <= slide < len(prs.slides):
            raise ToolError(f"Không có slide {slide} (có {len(prs.slides)}).")
        s = prs.slides[slide]
        shs = list(s.shapes)
        if not 0 <= shape < len(shs) or not shs[shape].has_text_frame:
            raise ToolError(f"Slide {slide} không có khung chữ số {shape}.")
        tf = shs[shape].text_frame
        lines = text if isinstance(text, list) else str(text).split("\n")
        first = tf.paragraphs[0]
        runs = list(first.runs)
        if runs:
            runs[0].text = lines[0] if lines else ""
            for r in runs[1:]:
                r.text = ""
        else:
            first.text = lines[0] if lines else ""
        for p in tf.paragraphs[1:]:
            p._p.getparent().remove(p._p)
        for ln in lines[1:]:
            np_ = tf.add_paragraph()
            np_.text = str(ln)
            np_.level = first.level
        if notes is not None:
            s.notes_slide.notes_text_frame.text = notes
        return save(prs, dst, existed=ex)

    @mcp.tool(annotations=de)
    @guard
    def ppt_delete(path: Path, slides: Annotated[list[int], Field(description="Số slide cần xoá (từ 0)")],
                   output: Out = None, overwrite: Over = False) -> dict:
        """Xoá slide khỏi file PowerPoint (có bản sao lưu). Hỏi người dùng trước khi xoá."""
        import pptx
        src, dst, ex = _target(path, output, PPT, overwrite)
        prs = pptx.Presentation(src)
        lst = prs.slides._sldIdLst
        items = list(lst)
        bad = [i for i in slides if not 0 <= i < len(items)]
        if bad:
            raise ToolError(f"Không có slide {bad} (có {len(items)}).")
        for i in sorted(set(slides), reverse=True):
            el = items[i]
            prs.part.drop_rel(el.rId)
            lst.remove(el)
        r = save(prs, dst, existed=ex)
        r.update({"deleted": sorted(set(slides)), "slides": len(prs.slides)})
        return r

    return mcp
