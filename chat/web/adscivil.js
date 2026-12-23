'use strict';
// Trang giới thiệu "ADSCivil BIM" (nút trên ribbon và trong menu ⋯). Chỉ cần sửa file này để đổi nội dung.
//   trialUrl : trang đăng ký dùng thử (https://...). Để trống thì nút hiện số điện thoại liên hệ thay cho trang.
//   image    : ảnh đặt cùng thư mục này, ví dụ 'adscivil.jpg'. Hiện khi đoạn phim chưa chạy được. Để trống thì không có ảnh.
//   clips    : [đoạn phim ngắn .mp4 không tiếng đặt cùng thư mục này, chú thích]. Chạy lần lượt rồi quay lại. Để [] thì chỉ hiện ảnh.
const ADSCIVIL = {
  title: 'ADSCivil BIM 2027',
  lead: 'Thiết kế hạ tầng giao thông trên một mô hình 3D, ngay trong CAD.',
  image: 'adscivil.jpg',
  clips: [['bim-tuyen.mp4', 'Tuyến, cầu trên địa hình 3D'], ['bim-sannen.mp4', 'Mạng đường và san nền 3D'], ['bim-cotthep.mp4', 'Cốt thép cầu 3D']],
  points: [
    ['Một mô hình liên tục', 'Sửa tuyến hoặc mặt cắt, trắc dọc, trắc ngang và khối lượng cập nhật theo'],
    ['Đường, nút giao', 'Mặt cắt theo TCVN, 6 mẫu nút giao khác mức, vạch sơn toàn tuyến 1 click'],
    ['Cầu, hầm, cống', 'Dựng 3D theo thư viện mẫu, sửa ngay trên bảng thuộc tính'],
    ['Hồ sơ từ mô hình', 'Trắc dọc, trắc ngang, khối lượng, IFC 4.3'],
    ['Trợ lý AI', 'Giao việc bằng tiếng Việt, AI làm trên bản vẽ, kỹ sư là người chốt'],
  ],
  ask: 'Bạn có muốn dùng thử không?',
  trialUrl: 'https://adscivil.vn/campaign/free-trial-s-ai-mcp',
  contact: 'Steve Tran, 0987 779 228',
};
if (typeof module !== 'undefined') module.exports = { ADSCIVIL };
