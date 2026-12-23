'use strict';
// Trang giới thiệu "ADSCivil BIM" (nút trên ribbon và trong menu ⋯). Chỉ cần sửa file này để đổi nội dung.
//   trialUrl : trang đăng ký dùng thử (https://...). Để trống thì nút hiện số điện thoại liên hệ thay cho trang.
//   image    : ảnh đặt cùng thư mục này, ví dụ 'adscivil.jpg'. Để trống thì không có ảnh.
const ADSCIVIL = {
  title: 'ADSCivil BIM 2027',
  lead: 'Thiết kế hạ tầng giao thông trên một mô hình 3D, ngay trong CAD.',
  image: 'adscivil.jpg',
  points: [
    ['Một mô hình liên tục', 'Sửa tuyến hoặc mặt cắt, trắc dọc, trắc ngang và khối lượng cập nhật theo'],
    ['Đường, nút giao', 'Mặt cắt theo TCVN, 6 mẫu nút giao khác mức, vạch sơn toàn tuyến 1 click'],
    ['Cầu, hầm, cống', 'Dựng 3D theo thư viện mẫu, sửa ngay trên bảng thuộc tính'],
    ['Hồ sơ từ mô hình', 'Trắc dọc, trắc ngang, khối lượng, IFC 4.3'],
    ['Trợ lý AI', 'Giao việc bằng tiếng Việt, AI làm trên bản vẽ, kỹ sư là người chốt'],
  ],
  ask: 'Bạn có muốn dùng thử miễn phí không?',
  trialUrl: 'https://adscivil.vn/campaign/free-trial-s-ai-mcp',
  contact: 'Steve Tran, 0987 779 228',
};
if (typeof module !== 'undefined') module.exports = { ADSCIVIL };
