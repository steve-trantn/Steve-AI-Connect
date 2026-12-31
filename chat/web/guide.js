'use strict';
// Nội dung trang "Hướng dẫn" (nút Hướng dẫn trên ribbon, menu ⋯, và tự mở một lần ở lần dùng đầu tiên). Sửa câu mẫu ở đây.
// Mỗi ví dụ: [việc cần làm, câu lệnh mẫu, ghi chú]. Bấm vào ví dụ thì câu mẫu vào ô nhập để sửa lại rồi mới gửi.
// Trang đăng ký chính thức của Claude cho người chưa có tài khoản; cùng địa chỉ với ClaudeSignupUrl trong app/core.ps1
const CLAUDE_SIGNUP = 'https://claude.ai/login';
const GUIDE = {
  steps: [
    ['Mở bản vẽ trong CAD', 'Lần đầu nên thử trên một bản sao.'],
    ['Bấm một ví dụ bên dưới', 'Câu mẫu hiện ở ô nhập, sửa lại cho đúng ý bạn.'],
    ['Bấm ➤ để gửi', 'AI làm xong thì xem kết quả ngay trên bản vẽ.'],
  ],
  groups: [
    ['Thử ngay: chỉ đọc, không đổi bản vẽ', [
      ['Xem bản vẽ có gì', 'Tóm tắt bản vẽ đang mở: đơn vị, có những layer nào, mỗi layer bao nhiêu đối tượng.'],
      ['Đếm block', 'Đếm số lượng từng loại block trong bản vẽ, xếp từ nhiều đến ít.'],
      ['Tính chiều dài, diện tích', 'Tính tổng chiều dài và diện tích các polyline tôi đang chọn.', 'Chọn đối tượng trong CAD trước khi gửi'],
      ['Tìm chữ', 'Tìm các chữ có nội dung "WC" trong bản vẽ và cho tôi biết vị trí.', 'Thay WC bằng chữ cần tìm'],
    ]],
    ['Vẽ và sửa', [
      ['Vẽ theo kích thước', 'Vẽ hình chữ nhật 6000 x 4000 mm tại điểm tôi bấm trên màn hình, rồi ghi kích thước các cạnh.', 'AI sẽ nhờ bạn bấm một điểm trong CAD'],
      ['Ghi kích thước', 'Ghi kích thước tất cả các cạnh của hình tôi đang chọn, đặt ra phía ngoài.', 'Chọn hình trước khi gửi'],
      ['Đổi layer', 'Chuyển các đối tượng tôi đang chọn sang layer KICHTHUOC, màu theo layer.', 'Thay KICHTHUOC bằng layer của bạn'],
      ['Vẽ song song', 'Offset polyline tôi đang chọn sang hai bên, mỗi bên 100 mm.', 'Chọn một polyline trước khi gửi'],
    ]],
    ['Khối lượng và kiểm tra', [
      ['Bóc khối lượng ra Excel', 'Bóc khối lượng bản vẽ: tổng chiều dài và diện tích theo từng layer, số lượng từng block, rồi xuất Excel.'],
      ['Soát lỗi bản vẽ', 'Soát lỗi bản vẽ này: đối tượng trùng, màu gán tay, kích thước sửa tay, chữ rỗng. Chỉ báo cáo, chưa sửa.'],
    ]],
    ['3D, BIM và PDF', [
      ['Dựng khối 3D từ mặt bằng', 'Đùn polyline kín tôi đang chọn thành khối 3D cao 3000 mm theo phương đứng, rồi chuyển sang góc nhìn 3D.', 'Chọn một polyline kín trước khi gửi'],
      ['Xuất IFC', 'Kiểm tra các khối 3D trong bản vẽ, cho tôi xem trước số lượng, rồi hỏi tôi chỗ lưu để xuất IFC4.'],
      ['Nhập PDF vào CAD', 'Nhập trang 1 của file PDF sau vào bản vẽ đúng tỷ lệ: ', 'Kéo file PDF từ Explorer thả vào khung chat'],
    ]],
    ['Tự động hoá', [
      ['Viết lệnh LISP', 'Viết lệnh LISP đánh số thứ tự 1, 2, 3… tại các điểm tôi bấm. Cho tôi xem mã trước khi lưu.'],
    ]],
  ],
  tips: [
    ['Nói rõ số và đơn vị', 'Nên viết "tường dày 200 mm, layer TUONG" thay vì "vẽ bức tường".'],
    ['Chọn trước, nói sau', 'Chọn đối tượng trong CAD rồi viết "các đối tượng tôi đang chọn".'],
    ['Sai thì hoàn tác', 'Gõ U hoặc UNDO trong CAD. Mỗi lần AI sửa là một bước.'],
    ['Kết quả chưa đúng ý', 'Viết tiếp trong khung chat, ví dụ "dịch chữ sang phải 500 mm", không cần làm lại từ đầu.'],
    ['Luôn kiểm tra lại', 'AI có thể nhầm. Kiểm tra số liệu trước khi đưa vào hồ sơ.'],
  ],
  faq: [
    ['AI báo không thấy bản vẽ', 'Mở CAD và một bản vẽ, rồi gửi lại câu hỏi.'],
    ['AI báo CAD đang bận', 'Bấm Esc trong CAD, đóng các hộp thoại đang mở rồi gửi lại.'],
    ['Màn hình tiếng Anh đòi đăng nhập', 'Làm theo dòng tiếng Việt ở phía dưới khung chat. Trợ lý AI cần tài khoản trả phí của hãng. Chưa có tài khoản Claude: menu ⋯, Thiết lập, bấm Đăng ký tài khoản Claude.'],
    ['Chữ tiếng Việt trong bản vẽ bị lỗi', 'Bấm nút Sửa font trên ribbon Steve AI (lệnh SUAFONT): chuyển font cũ TCVN3, VNI sang Unicode, không cần AI.'],
    ['Muốn dùng AI trong Word, Excel', 'Dùng add-in chính hãng: trong Office mở Add-ins, tìm Claude hoặc ChatGPT.'],
    ['Chưa có trợ lý AI', 'Mở menu ⋯, chọn Thiết lập, rồi bấm Cài và kết nối.'],
  ],
};
if (typeof module !== 'undefined') module.exports = { GUIDE, CLAUDE_SIGNUP };
