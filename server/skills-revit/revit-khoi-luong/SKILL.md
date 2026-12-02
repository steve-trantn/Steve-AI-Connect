---
name: revit-khoi-luong
title: Bóc khối lượng Revit
description: Bóc khối lượng từ mô hình Revit (số lượng, chiều dài, diện tích, thể tích theo type hoặc level), ghi rõ nguồn từng số và xuất Excel.
---

# Skill: Bóc khối lượng từ Revit

1. `info` để biết dự án và đơn vị. `list_categories` để biết mô hình có những category nào, bao nhiêu phần tử.
2. Hỏi người dùng nếu chưa rõ: **category nào** (tường, sàn, cột...), **theo gì** (type, level, hay một tham số như Mark, Phase), **cần chỉ tiêu nào** (m, m², m³, cái).
3. Gọi `quantities` với `category` và `group_by` (ví dụ `type`, `level`, `type+level`). Có thể lọc thêm `level`, `type`, `where`.
4. Đọc kỹ kết quả:
   - `sources`: tham số Revit mà từng số lấy ra. Nói rõ cho người dùng.
   - `n_with_area` nhỏ hơn `count`: có phần tử không có tham số đó nên **không được cộng**. Báo và nêu mã vài phần tử (`list_elements` với `where`) để họ kiểm tra.
   - Diện tích tường Revit là diện tích **đã trừ cửa**; thể tích bê tông đã trừ phần giao nhau do Revit tính. Nói điều này nếu người dùng so với bóc tay.
5. Trình bày bảng: nhóm, số lượng, chỉ tiêu, tổng. Đơn vị m, m², m³.
6. Muốn ra Excel: hỏi đường dẫn, báo "sẽ ghi file ra đĩa", chờ đồng ý rồi `export_xlsx` (headers + rows lấy đúng từ kết quả, không tự tính lại).
7. Không tự làm tròn bớt. Nếu người dùng cần cộng hao hụt, nói rõ hệ số đang áp dụng.
