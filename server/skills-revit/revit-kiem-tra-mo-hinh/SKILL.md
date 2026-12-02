---
name: revit-kiem-tra-mo-hinh
title: Soát mô hình Revit
description: Soát mô hình Revit (cảnh báo, phòng chưa đặt, phần tử thiếu tham số, level, link chưa nạp) rồi báo cáo; chỉ sửa khi người dùng đồng ý.
---

# Skill: Soát mô hình Revit

Chỉ **đọc**, không sửa gì cho tới khi người dùng đồng ý.

1. `info`, `list_levels`, `list_links`: dự án đã lưu chưa (`modified`), có link nào `loaded=false`, level có tên/cao độ lạ (trùng cao độ, lệch).
2. `list_warnings`: đọc `by_text` (nhóm cảnh báo nhiều nhất). Báo tổng và 5 nhóm đầu. Với nhóm quan trọng (phần tử chồng nhau, tường trùng, phòng không kín), đưa vài mã phần tử để người dùng bấm tới (`select` với `show=true` nếu họ muốn).
3. `list_rooms`: phòng `placed=false` (chưa đặt hoặc không kín) và phòng diện tích 0.
4. Thiếu tham số: với category người dùng quan tâm, `list_elements` với `where` `{"param":"Mark","op":"empty"}` (hoặc tham số họ nêu), dùng `count_only` trước để biết quy mô.
5. Phần tử không có level: `list_elements` rồi xem trường `level` trống.
6. Báo cáo ngắn: việc nào **ổn**, việc nào **có vấn đề** (kèm số lượng và ví dụ mã), việc nào **không kiểm được** và vì sao.
7. Đề xuất cách sửa nhưng không tự làm. Nếu người dùng đồng ý sửa tham số: `set_params` cho đúng các mã đã báo, rồi nhắc họ có thể Ctrl+Z.
