"""Excel file of the block statistics made by the CAD command TKBLOCK (templates/SteveAI.lsp). No AI involved.
pythonw tk_xlsx.py <rows.txt (UTF-16, kind<TAB>name<TAB>count per line)> <out.xlsx> <drawing name>
Writes the file, then opens it. If the file is open in Excel (locked), a numbered copy is written instead."""
import datetime
import os
import sys

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side


def build(rows, dwg):
    wb = Workbook()
    ws = wb.active
    ws.title = "Thống kê"
    thin = Side(style="thin", color="9CA3AF")
    box = Border(left=thin, right=thin, top=thin, bottom=thin)
    ws.append(["THỐNG KÊ BLOCK / ĐỐI TƯỢNG"])
    ws.append([f"Bản vẽ: {dwg}    ·    Ngày: {datetime.date.today():%d/%m/%Y}"])
    ws.append([])
    ws.append(["STT", "Tên block / đối tượng", "Loại", "Số lượng"])
    head = ws.max_row
    for i, (kind, name, count) in enumerate(rows, 1):
        ws.append([i, name, "Block" if kind == "B" else "Đối tượng", count])
    last = ws.max_row
    ws.append(["", "TỔNG CỘNG", "", f"=SUM(D{head + 1}:D{last})" if last > head else 0])
    ws.merge_cells(start_row=1, start_column=1, end_row=1, end_column=4)
    ws.merge_cells(start_row=2, start_column=1, end_row=2, end_column=4)
    ws["A1"].font = Font(bold=True, size=14)
    ws["A1"].alignment = Alignment(horizontal="center")
    ws["A2"].font = Font(italic=True, color="4B5563")
    ws["A2"].alignment = Alignment(horizontal="center")
    for r in range(head, ws.max_row + 1):
        for c in range(1, 5):
            cell = ws.cell(r, c)
            cell.border = box
            cell.alignment = Alignment(horizontal="left" if c in (2, 3) else "center", vertical="center")
    for c in range(1, 5):
        h = ws.cell(head, c)
        h.font = Font(bold=True, color="FFFFFF")
        h.fill = PatternFill("solid", fgColor="1F4E79")
        ws.cell(ws.max_row, c).font = Font(bold=True)
    for col, w in zip("ABCD", (7, 42, 12, 12)):
        ws.column_dimensions[col].width = w
    ws.freeze_panes = ws.cell(head + 1, 1)
    return wb


def main():
    src, out, dwg = sys.argv[1], sys.argv[2], (sys.argv[3] if len(sys.argv) > 3 else "")
    rows = []
    with open(src, encoding="utf-16") as f:
        for line in f:
            p = line.rstrip("\r\n").split("\t")
            if len(p) >= 3 and p[1]:
                try:
                    rows.append((p[0], p[1], int(float(p[2]))))
                except ValueError:
                    continue
    wb = build(rows, dwg)
    base, ext = os.path.splitext(out)
    target, n = out, 1
    while True:
        try:
            wb.save(target)
            break
        except PermissionError:   # the file is open in Excel
            n += 1
            if n > 50:
                raise
            target = f"{base} ({n}){ext}"
    try:
        os.remove(src)
    except OSError:
        pass
    os.startfile(target)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:   # pythonw has no console: leave the reason where support can find it
        with open(os.path.join(os.environ.get("TEMP", "."), "steveai-tkblock-error.txt"), "w", encoding="utf-8") as f:
            f.write(repr(e))
        raise
