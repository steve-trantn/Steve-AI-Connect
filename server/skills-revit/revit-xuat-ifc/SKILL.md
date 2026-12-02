---
name: revit-xuat-ifc
title: Xuất IFC từ Revit
description: Xuất mô hình Revit ra IFC (IFC4 hoặc IFC2x3) bằng bộ xuất của Revit, kiểm trước khi xuất và báo kết quả.
---

# Skill: Xuất IFC từ Revit

Việc này ghi file ra đĩa và **UNDO không hoàn tác được**: nói với người dùng và chờ đồng ý.

1. `info` (dự án đã lưu chưa?), `list_documents` nếu mở nhiều dự án.
2. Hỏi: **phiên bản IFC** (IFC4 mặc định; hệ thống nhận IFC2x3 thì dùng `IFC2x3CV2`), **xuất cả mô hình hay một view** (`view_id`: chỉ phần tử nhìn thấy trong view đó), **đường dẫn file**.
3. Kiểm nhanh trước khi xuất: `list_warnings` (nhắc nếu có nhiều cảnh báo), `list_links` (link chưa nạp sẽ không có trong IFC).
4. Báo đường dẫn sẽ ghi, chờ đồng ý, rồi `export_ifc` (`base_quantities=true` để có khối lượng cơ bản).
5. Báo lại: đường dẫn, dung lượng, phiên bản. Nói rõ đây là **IFC do bộ xuất của Revit tạo**; muốn đổi thiết lập ánh xạ (Property Sets, Export Options) thì người dùng chỉnh trong Revit (Export IFC).
6. Gợi ý người dùng mở IFC trong một phần mềm xem IFC để kiểm; không khẳng định IFC "đúng" khi chưa ai mở xem.
