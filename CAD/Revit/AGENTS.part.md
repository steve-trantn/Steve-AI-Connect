
## Revit: server `revit`

Điều khiển Revit đang mở qua add-in Steve AI MCP Connect (cầu nối trong Revit) bằng Steve CAD MCP. Đơn vị vào/ra: chiều dài **mm**, diện tích m², thể tích m³, góc độ.

- **Bắt đầu:** `info` (dự án, đơn vị, view đang mở). "Phần tử này / đang chọn" → `get_selection`. Nhiều Revit cùng mở → `use_revit`.
- **Đọc:** `list_documents`, `list_levels`, `list_views`, `list_categories` (xem có gì và bao nhiêu), `list_elements` (bắt buộc có bộ lọc: category, level, type, `where` theo tham số; có phân trang), `get_element` (toàn bộ tham số), `list_types`, `list_rooms`, `list_schedules`, `get_schedule`, `list_sheets`, `list_links`, `list_warnings`, `screenshot`
- **Bóc khối lượng:** `quantities` (số lượng, chiều dài, diện tích, thể tích theo type / level / tham số, ghi rõ nguồn từng số), `export_xlsx`
- **Vẽ:** `create_wall`, `create_floor`, `create_level`, `place_family` (cột, cửa, thiết bị; family phải đã nạp trong dự án)
- **Sửa:** `set_params` (nhiều phần tử một lần; `target=type` sửa cả type), `move`, `copy`, `rotate`, `delete`, `select`, `set_view`
- **File:** `export_ifc` (bộ xuất IFC của Revit), `save`, `undo`, `redo`
- **Hỏi người dùng trên màn hình:** `pick_objects`, `pick_points`
- **Skill:** `list_skills`, `get_skill` (bóc khối lượng, soát mô hình, xuất IFC). Việc nhiều bước thì đọc skill rồi làm theo.
- Mỗi lần gọi tool sửa mô hình là **một** bước Undo trong Revit (người dùng bấm Ctrl+Z).
- Add-in chạy trong Revit nên chỉ làm được khi Revit đang rảnh. Tool báo hết giờ nghĩa là Revit đang bị hộp thoại chặn hoặc đang ở giữa một lệnh (vẽ, chọn): nhờ người dùng đóng hộp thoại hoặc nhấn Esc.
- Revit hỏi tin cậy add-in lần đầu: người dùng chọn **Always Load**.
- Không có tool vẽ dầm, mái, cầu thang, mặt cắt. Việc đó nhờ người dùng làm trong Revit, hoặc nói rõ giới hạn.
