## Office (Word, Excel, PowerPoint): server `office`

Đọc và sửa **file** .docx, .xlsx, .pptx trên máy người dùng bằng Steve AI Connect. Không cần cài Microsoft Office; không điều khiển cửa sổ Word/Excel đang mở.

- **Bắt đầu:** `office_info` (thư mục được phép). File nằm ở thư mục khác: gọi `allow_folder`, hộp thoại hiện lên để **người dùng** tự chọn thư mục. Nói trước với người dùng là sẽ có hộp thoại. Không được chọn cả ổ đĩa, thư mục Windows hay Program Files. Đường mạng (\\máy\thư mục) không dùng được: nhờ chép file về máy.
- **Tìm, đọc:** `list_files`, `read_document` (Word, Excel, PowerPoint, PDF, CSV, TXT; file dài thì đọc tiếp bằng `next_offset`), `word_read`, `excel_info`, `excel_read`, `excel_find`, `ppt_read`
- **Word:** `word_create` (tiêu đề, đoạn, gạch đầu dòng, bảng, ảnh, ngắt trang; dùng được file mẫu của công ty), `word_add`, `word_replace` (điền mẫu `{{...}}`, giữ định dạng), `word_table`, `word_delete`
- **Excel:** `excel_create`, `excel_write` (giá trị, công thức), `excel_append`, `excel_format` (đậm, màu, định dạng số, khung, gộp ô, độ rộng cột, cố định dòng, bộ lọc), `excel_sheet`
- **PowerPoint:** `ppt_create` (từ file mẫu của công ty nếu có), `ppt_add`, `ppt_replace`, `ppt_set_text`, `ppt_delete`
- **Xem, hoàn tác:** `open_file` (mở file bằng phần mềm của máy để người dùng xem), `restore_backup` (hoàn tác lần sửa gần nhất của một file)
- Đọc file trước khi sửa. Muốn giữ bản gốc thì dùng tham số `output` để lưu ra file mới, ví dụ điền mẫu hợp đồng, báo cáo.
- Tool không ghi đè file có sẵn. Chỉ đặt `overwrite=true` khi người dùng đã đồng ý. Mỗi lần sửa file đều có bản sao lưu.
- Xoá đoạn, bảng, slide, sheet: hỏi người dùng trước.
- File đang mở trong Word/Excel thì không ghi được: nhờ người dùng đóng file, hoặc lưu ra tên khác.
- Công thức Excel do tool ghi chỉ có kết quả khi mở file trong Excel. Muốn biết số thì tự tính rồi ghi giá trị, hoặc báo người dùng mở file.
- Không sửa file có macro (.xlsm, .docm, .pptm): chỉ đọc được. Không ghi công thức gọi chương trình, mạng hay file khác.
- Số liệu lấy từ bản vẽ CAD hoặc Revit để đưa vào Excel/Word: ghi rõ nguồn từng số.
