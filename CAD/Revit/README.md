# Revit

Revit không có COM như ZWCAD/AutoCAD. Steve AI MCP Connect cài một **add-in** (`SteveRevit.dll`) vào Revit. Add-in mở một named pipe `steve-revit-<pid>`, chỉ tài khoản Windows đang đăng nhập mới mở được. Server `revit` (cùng Steve CAD MCP, `server/run.py --cad revit`) gửi lệnh qua pipe, add-in chạy trong Revit và chạy từng lệnh trong một Transaction (một bước Undo).

| Bản Revit | Add-in build |
|---|---|
| 2022, 2023, 2024 | `net48` (biên dịch với API 2024) |
| 2025, 2026 | `net8` (biên dịch với API 2025) |
| 2027 | `net10` (biên dịch với API 2027) |

Setup.exe và `SteveCADConnect.ps1 -Connect -Cad revit` tự cài add-in và nối server `revit` với Claude Code / Codex. Cài tay: `app\revit.ps1 -Install` / `-Uninstall` / `-List` / `-Connect`. Biên dịch: `build\build-revit.ps1` (`build-exe.ps1` gọi sẵn). Cửa sổ nâng cao (gui.ps1) chưa có thẻ Revit: Revit đi qua Setup và dòng lệnh. Revit chưa có ribbon hay khung chat Steve AI bên trong, dùng Claude Code hoặc Codex bên ngoài.

Lần đầu mở Revit sau khi cài, Revit hỏi có tin cậy add-in không: chọn **Always Load**.

**Trạng thái:** biên dịch được với Revit API 2024, 2025, 2027 và giao thức pipe đã chạy thử bằng add-in giả. **Chưa chạy trong Revit thật** (máy phát triển chưa cài Revit). Bản 2022, 2023, 2026 chưa được biên dịch riêng.

Tool chưa có: dầm, mái, cầu thang, mặt cắt, tạo/sửa schedule, family editor.
