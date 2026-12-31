'use strict';
// Trang "Giới thiệu" (menu ⋯): tác giả và phần mềm S-Studio. Chỉ cần sửa file này để đổi nội dung.
// Địa chỉ Facebook và S-Studio cũng có trong app/core.ps1 (cửa sổ Giới thiệu & ghi nguồn): sửa thì sửa cả hai.
const ABOUT = {
  title: 'Giới thiệu',
  headline: 'Ứng dụng AI vào công việc của doanh nghiệp',
  name: 'Trung Nguyên',
  phone: '0987 779 228',
  facebook: 'https://web.facebook.com/s.trantrungnguyen',
  points: [
    ['Đào tạo AI', 'Dạy đội ngũ dùng AI ngay trên công việc hằng ngày, làm được sau buổi học.'],
    ['Làm app theo yêu cầu', 'Tự động hoá việc lặp lại: hồ sơ, báo cáo, kiểm tra, bóc tách số liệu.'],
    ['Triển khai BIM hạ tầng', 'ADSCivil, ZWCAD, CDE cho đơn vị thiết kế, nhà thầu.'],
  ],
  proof: 'Steve AI Connect và S-Studio đều được làm theo cách này.',
  product: {
    title: 'S-Studio: xem và bàn giao mô hình IFC',
    lead: 'Miễn phí, giao diện tiếng Việt, chạy trên Windows, không cần cài thêm phần mềm.',
    image: 'sstudio.jpg',
    points: [
      ['Xem mô hình IFC', 'Cây cấu trúc, thuộc tính, mặt cắt, đo tọa độ, cao độ, chiều dài'],
      ['Ảnh bay lên địa hình', 'Phủ ảnh, cắt địa hình theo công trình, xuất IFC có ảnh'],
      ['Bàn giao', 'Gộp nhiều mô hình, xuất HTML 3D bấm đúp là xem, kiểm IFC trước khi giao'],
    ],
    url: 'https://github.com/steve-trantn/Sstudio',
  },
};
if (typeof module !== 'undefined') module.exports = { ABOUT };
