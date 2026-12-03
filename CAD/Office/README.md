# Office: Word, Excel, PowerPoint

Server MCP `office` (`server/stevecad/office.py`, chạy bằng `run.py --cad office`) cho trợ lý AI đọc và sửa **file** .docx, .xlsx, .pptx.

- Không cần cài Microsoft Office. Server dùng ba thư viện mã nguồn mở python-docx, openpyxl, python-pptx (MIT) để đọc/ghi thẳng file. File mở được bằng Word, Excel, PowerPoint, WPS, LibreOffice.
- Không gọi mạng.
- Chỉ làm việc trong các thư mục được phép:
  - Tài liệu (Documents), Desktop, Downloads, OneDrive, thư mục làm việc AI.
  - Thư mục người dùng tự thêm qua hộp thoại `allow_folder`. AI không tự thêm được, và không thêm được cả ổ đĩa hay thư mục hệ thống.
- Từ chối đường mạng (UNC) và luồng dữ liệu ẩn (ADS). Liên kết/junction được giải về đường thật trước khi kiểm tra.
- Không ghi đè file có sẵn nếu không có `overwrite=true`. Mọi lần sửa đều sao lưu trước vào `%LOCALAPPDATA%\SteveCADConnect\office-backup` (giữ 10 bản mỗi file). Hoàn tác bằng `restore_backup`.
- Không sửa file macro (.xlsm/.docm/.pptm). Chặn công thức Excel gọi chương trình (CALL, REGISTER, EXEC, DDE), gọi mạng (WEBSERVICE, http, \\máy) hoặc liên kết sang workbook khác.
- Kết nối Office là tuỳ chọn: chỉ khi người dùng tích "Office" ở bước 1 (hoặc trong Setup).

Kiểm tra: `tests/office.py` (dùng file thật trong thư mục tạm, không cần Office).

## Vì sao tự viết

Trước khi viết, chúng tôi đã xem các MCP Office mã nguồn mở (12/2026):

| Nguồn | Lý do không dùng nguyên trạng |
|---|---|
| haris-musa/excel-mcp-server | Cần `mcp` 2.x, không chạy chung với `mcp` 1.30 của sản phẩm |
| GongRzhe Office-Word / Office-PowerPoint | Đã lưu trữ (archive), ngừng bảo trì từ 12/2025 |
| Bản Word đang bảo trì (fork) | Dùng gói `fastmcp` bên thứ ba, không chặn đường dẫn, có tool gỡ mật khẩu tài liệu |
| PowerPoint qua COM | Cần cài PowerPoint, tải ảnh qua mạng |
| markitdown-mcp | Đọc được file và URL bất kỳ |

Không chép mã của các dự án trên.
