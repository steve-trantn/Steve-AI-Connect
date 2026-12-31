# Steve AI Connect

**Kết nối ZWCAD · AutoCAD · ADSCivil · Revit với Claude · ChatGPT · Antigravity (Gemini) bằng một cú bấm.**

Sau khi kết nối, bạn chỉ cần trò chuyện với trợ lý AI bằng tiếng Việt và nó sẽ **điều khiển trực tiếp phần mềm đang mở**: đọc layer và đối tượng, vẽ, sửa, chèn block, chạy lệnh, dựng 3D, xuất IFC, tra tiêu chuẩn TCVN (với ADSCivil), đọc mô hình Revit, lập file Excel... Việc kết nối dùng **MCP** (Model Context Protocol).

![Steve AI Connect](docs/screenshot.png)

> **Liên hệ hỗ trợ:** Steve Tran | 0987 779 228

## Dùng thế nào

1. **Tải về:** vào trang [**Releases**](https://github.com/steve-trantn/Steve-AI-Connect/releases/latest) và chọn một trong hai file (mỗi bản là một file duy nhất, gửi qua Zalo, email, USB đều được):

   | File | Dùng khi |
   |---|---|
   | **`Steve-AI-Connect-Full-*.exe`** (khoảng 80 MB) | **Cài máy mới.** Đã có sẵn Python 3.12 và mọi thư viện: cài nhanh, không cần Internet cho phần này, không cần winget. Nên dùng cho máy khách, máy công ty có tường lửa. |
   | **`Steve-AI-Connect-Setup-*.exe`** (khoảng 1 MB) | Máy đã cài bản cũ, hoặc máy có Internet ổn định. Thư viện tải khi cài. Công cụ tự cập nhật bằng file này. |

2. **Bấm đúp file exe.** Màn đầu tiên liệt kê phần mềm tìm thấy trên máy (ZWCAD, AutoCAD, ADSCivil, Revit): đã **chọn sẵn**; bỏ chọn thứ không dùng, đọc điều khoản và tích ô đồng ý (chỉ một lần cho mỗi phiên bản điều khoản) rồi bấm **Cài đặt**. Trước đó file cài chưa ghi gì lên máy. File cài tự làm phần còn lại: chép chương trình (không cần quyền admin), chuẩn bị Python, nạp tab **Steve AI** vào CAD đã chọn, nối với các trợ lý AI đã có trên máy. Cài xong hiện **Cài đặt thành công**; bấm **Đóng** là trợ lý AI tự mở lần đầu. CAD mở lên là có sẵn tab **Steve AI**; CAD đang mở lúc cài thì đóng rồi mở lại.
3. **Đăng nhập trợ lý (lần đầu):** trợ lý hỏi tài khoản của hãng ngay trong khung chat, bằng tiếng Anh; dòng chữ vàng phía dưới dịch sang tiếng Việt và chỉ cần bấm gì. Trợ lý nào cũng cần **tài khoản trả phí** (gói miễn phí không dùng được): ChatGPT Plus/Pro, Google AI Plus trở lên hoặc Claude Pro/Max.
4. **Trong CAD:** mở bản vẽ, sang tab **Steve AI** trên ribbon, bấm **Steve AI** (hoặc gõ `AI`). Lần đầu hiện trang **Hướng dẫn** có sẵn câu lệnh mẫu: bấm một câu rồi gửi, hoặc tự gõ bằng tiếng Việt, ví dụ *"Bản vẽ đang mở có những layer nào?"*.

Muốn thêm hoặc nối lại trợ lý: nút **Thiết lập** trên ribbon (lệnh `STEVECAD`) hoặc menu **⋯ → Thiết lập trợ lý AI** trong khung chat. Máy chưa có trợ lý nào thì trang này tự mở.

### Cửa sổ Steve AI Connect (Start menu)

Một màn hình, một nút:

- Đã chọn phần mềm và trợ lý AI ở màn cài đặt thì **không phải chọn lại**: cửa sổ chỉ có một nút. Muốn đổi: menu **•••** → **Đổi phần mềm, trợ lý**.
- Bấm **Kết nối**: công cụ tự cài phần còn thiếu, nối, kiểm tra rồi mở trợ lý. Những lần sau nút là **Mở trợ lý**. Có lỗi thì hiện một câu, nút **Thử lại** và *Xem chi tiết*.

Mọi thứ khác nằm trong menu **•••** ở góc trên: Công cụ & Skill (có ô tìm kiếm, nhấp đúp một skill để chạy), câu lệnh mẫu, thư mục làm việc, **Kết nối nâng cao** (từng mục, kiểm tra, ngắt, nhật ký), Tùy chọn, giao diện sáng / tối, hỗ trợ, gỡ cài đặt.

### Câu hỏi để thử (ZWCAD, AutoCAD)

| Mục đích | Câu hỏi |
|---|---|
| Đọc | "Bản vẽ có những layer nào, mỗi layer bao nhiêu đối tượng?" |
| Tính | "Tính tổng chiều dài và diện tích các polyline đang chọn." |
| Đếm | "Đếm số lượng từng loại block trong bản vẽ." |
| Dọn | "Tìm các đối tượng bị trùng trên layer 0 (chưa xoá)." |
| Vẽ | "Tạo layer AI-TEST màu đỏ, vẽ hình chữ nhật 1000×500 tại gốc toạ độ rồi ghi kích thước các cạnh." |
| Sửa | "Chuyển các text đang chọn sang layer TEXT màu vàng." |
| Xem | "Chụp màn hình và cho biết bản vẽ đang có gì." |
| 3D | "Dựng cống 3D từ bản vẽ này: cao độ đáy đầu vào 3.31, đầu ra 3.25, tuyến cống hướng 30°." |
| IFC | "Đặt cống về toạ độ X=..., Y=..., góc 30°, đặt layer theo tên cống và lý trình rồi xuất IFC 4.3." |
| PDF | "Đọc bản vẽ cống trong D:\cong.pdf và dựng mô hình 3D." |
| Cống hàng loạt | "Dựng cống tròn D1000 dài 12 m tại X=..., Y=..., hướng 30°, dốc 0,5 % và cống hộp 2x2,4 m dài 8 m tại ..., xuất IFC." |

### Revit

- **Revit** (từ v1.11, bản thử): add-in Steve AI chạy trong Revit 2024–2027, 38 tool. Trợ lý AI đọc phần tử, tham số, phòng, bảng thống kê; bóc khối lượng; vẽ tường, sàn, đặt family; sửa tham số hàng loạt; xuất IFC. Mỗi lần sửa là một bước Ctrl+Z. Revit chưa có khung chat bên trong, nên dùng Claude Code hoặc Codex chạy ngoài Revit. Lần đầu mở Revit, chọn **Always Load** cho add-in.
- **Word, Excel, PowerPoint:** Steve AI Connect không còn kết nối Office riêng. Dùng add-in chính hãng: tìm "Claude" hoặc "ChatGPT" trong Office → Add-ins. Xuất Excel từ CAD và Revit vẫn có như cũ.
- Ở màn cài đặt, chọn phần mềm cần dùng với AI (đổi sau: **•••** → **Đổi phần mềm, trợ lý**). Chỉ phần mềm được chọn mới được kết nối; máy mới chọn sẵn mọi phần mềm tìm thấy.

| Mục đích | Câu hỏi |
|---|---|
| Excel | "Lập file Excel khối lượng từ các block đang đếm được, lưu vào Tài liệu." |

Khởi động lại máy cũng không mất kết nối. Từ v1.10 không còn shortcut trên Desktop (shortcut cũ được gỡ); **Steve AI Connect** và **Steve AI** nằm trong Start menu.

| Muốn | Làm |
|---|---|
| Ngắt kết nối | Thẻ **Kết nối (nâng cao)**: tích chọn mục muốn ngắt, bấm **Ngắt kết nối** |
| Kiểm tra | Mở phần mềm CAD, bấm **Kiểm tra**: công cụ đọc thử danh sách layer của bản vẽ đang mở |
| Gỡ bỏ | **Tùy chọn nâng cao → Gỡ cài đặt**, hoặc chạy `Uninstall.cmd`, hoặc vào *Settings → Apps → Steve AI Connect → Uninstall* |

> File exe chưa có chữ ký số nên Windows SmartScreen có thể cảnh báo "Windows protected your PC": bấm **More info → Run anyway** (Thông tin thêm → Vẫn chạy).

## Phần mềm hỗ trợ

| CAD | MCP server | Yêu cầu | Chi tiết |
|---|---|---|---|
| **ZWCAD** | **Steve CAD MCP** (viết riêng, [server/](server)), 79 tool | ZWCAD 2020+; Python tự cài nếu thiếu | [CAD/ZWCAD](CAD/ZWCAD) |
| **AutoCAD** | **Steve CAD MCP**, cùng 79 tool | AutoCAD 2018+ (bản đầy đủ, không phải LT) | [CAD/AutoCAD](CAD/AutoCAD) |
| **ADSCivil** | `AdsMcpServer.exe` có sẵn trong ADSCivil 2027, khoảng 290 tool nghiệp vụ | ADSCivil NW 2027 For ZWCAD 2026 | [CAD/ADSCivil](CAD/ADSCivil) |
| **Revit** (bản thử) | add-in Steve AI ([revit/](revit)) + server `revit`, 38 tool | Revit 2024–2027 | [CAD/Revit](CAD/Revit) |

Máy có phần mềm nào thì ô đó mới bật. Nối nhiều phần mềm cùng lúc được: mỗi phần mềm là một server riêng (`zwcad`, `autocad`, `adscivil`, `revit`).

**Steve CAD MCP (ZWCAD, AutoCAD) có gì:**

- **Gom UNDO:** mỗi lần AI sửa bản vẽ là **một** bước UNDO.
- **Ghim bản vẽ:** đổi tab giữa chừng thì AI không vẽ nhầm sang bản vẽ khác.
- **Lọc ngay trong CAD:** bản vẽ lớn vẫn đọc nhanh.
- **Đọc đối tượng đang chọn:** AI biết "các đối tượng này" là gì.
- **Tool tính toán:** chiều dài, diện tích, đếm block, tìm đối tượng trùng nhau.
- **Ghi kích thước tự động** cho mọi cạnh.
- **Chụp màn hình:** AI tự xem kết quả đã vẽ.
- **Dựng 3D:** mặt cắt trong bản vẽ được đưa lên đúng hướng tuyến, góc chéo, cao độ, độ dốc rồi đùn thành khối solid. Các khối cộng, trừ, giao và cắt chéo được.
- **Toạ độ thật, layer tự động, xuất IFC4 / IFC4.3:** đưa mô hình về toạ độ công trình; đặt layer theo tên cống + lý trình + bộ phận; xuất IFC có thông tin phi hình học (công trình, lý trình, bộ phận, vật liệu, khối lượng).
- **Dựng cống hàng loạt từ thư viện:** thư viện 33 loại cống (tròn, hộp đúc sẵn, hộp đổ tại chỗ, cống bản) kèm đầu cống. AI chỉ cần một bảng `tên;loại;X;Y;Z;hướng;dài;dốc` là dựng đủ đốt cống, móng, lót, tường đầu, tường cánh, sân, chân khay (cống đổ tại chỗ có cả cốt thép minh hoạ) rồi xuất một file IFC. Số nào khác bản vẽ thì ghi đè ngay trong bảng. Ba kiểu đầu cống lấy từ bản vẽ thật:

  | Cống tròn D1250: tường đầu lớn | Cống tròn D1000: đầu nhỏ, cánh loe | Cống hộp 2,0×2,4 m: đầu loa |
  |---|---|---|
  | ![Cống tròn D1250](docs/cong-3d-d1250.png) | ![Cống tròn D1000](docs/cong-3d-d1000.png) | ![Cống hộp 2,0x2,4 m](docs/cong-3d-hop.png) |

  Kích thước trong thư viện là số mẫu, phải đối chiếu hồ sơ dự án; thép là quy tắc minh hoạ, không thay bảng thép thiết kế.
- **Đọc PDF:** xem trang PDF như ảnh, hoặc nhập nét vẽ vector vào bản vẽ.
- **Đọc chữ font TCVN3/VNI:** chữ trong bản vẽ cũ được giải mã sang Unicode.
- **Skill:** quy trình làm sẵn cho việc nhiều bước. `cong-3d` (dựng cống 3D từ DWG/PDF), `viet-lisp` (viết, kiểm tra và chạy thử AutoLISP trên bản vẽ nháp), `kiem-tra-ban-ve` (soát lỗi), `boc-khoi-luong` (bóc khối lượng, xuất Excel), `chuan-layer`, `pdf-sang-cad`, `khung-ten` (điền khung tên, danh mục bản vẽ), `xuat-ifc` (xuất khối 3D ra IFC4 / IFC4X3), `tdtn2ntd` (chuyển số liệu trắc ngang TDT `.tdtn` sang NTD cho ADSCivil, giữ mã địa vật), `tao-skill` (biến quy trình của bạn thành skill riêng, lưu ở `Steve-CAD-AI\skills`).
- **Báo lỗi tiếng Việt:** báo rõ khi CAD đang bận hoặc bị hộp thoại chặn.

Chi tiết: [server/README.md](server/README.md).

## Steve AI: làm việc với AI ngay trong CAD

- **Một ô nhập, viết như ô chat thường:** ô tự cao lên theo chữ, Shift+Enter xuống dòng, **Ctrl+V dán ảnh** (ảnh lưu trong `Steve-CAD-AI\Anh`, tự xoá sau 14 ngày), ↑ lấy lại câu đã gửi, Tab dùng câu Claude gợi ý. Khi AI hỏi (xin phép, chọn model) thì trả lời bằng ↑ ↓, số, Enter.
- **Khung chat:** trong ZWCAD, AutoCAD / Civil 3D (2021-2024, 2026-2027), gõ `AI` là khung Steve AI tự gắn cạnh bản vẽ (`STEVEAIPANEL` để ẩn/hiện). Từ công cụ, shortcut hoặc AutoCAD 2025 thì khung chat mở thành cửa sổ riêng. Cần Windows 10 1809+ và Microsoft Edge WebView2; thiếu thì dùng cửa sổ terminal như trước (hoặc tự chọn trong ••• → Tùy chọn).
- **Bảng không cần AI:** *Kiểm tra bản vẽ*, *Bóc khối lượng*, *Khung tên*, *Chuẩn layer* mở thành bảng ngay trong khung gắn vào CAD (ribbon hoặc nút **＋**): quét, zoom, sửa, xuất Excel, không tốn lượt AI. Việc khó hơn thì bấm **Nhờ AI** trong bảng.
- **Kiểm tra KCS (bản thử, miễn phí):** nút *Kiểm tra tuyến* trên ribbon đọc file đã lưu của bản vẽ đang mở (hiện đọc được tim tuyến và trắc dọc vẽ bằng ADSCivil, không cần cài ADSCivil), so từng chỉ tiêu với **TCVN 5729:2012** (đường cao tốc) hoặc **TCVN 4054:2005** (đường ô tô) theo cấp đường bạn chọn, ghi *Không đạt / Cần giải trình / Khuyến nghị / Lệch số liệu*, zoom tới chỗ lỗi, đánh dấu lên bản vẽ (mỗi dấu một block trên layer `KCS-…`), đưa bảng kết quả lên bản vẽ và xuất Excel. Mỗi dòng có nút *Kết quả đúng / Báo sai* để góp ý (lưu trên máy bạn, `Steve-CAD-AI\KCS\phan-hoi.jsonl`). Kết quả là gợi ý kiểm tra, kỹ sư quyết định. Siêu cao, trắc ngang, vạch sơn, biển báo: đang làm.
- **Sửa font tiếng Việt (không cần AI):** nút *Sửa font* trên ribbon hoặc gõ `SUAFONT`. Chuyển chữ dùng bảng mã cũ **TCVN3** (`.VnTime`, `.VnArialH`…), **VNI** (`VNI-Times`…) và font SHX tiếng Việt trong cả bản vẽ sang **Unicode**: chữ đơn, MTEXT, chữ trong block, thuộc tính khung tên, chữ kích thước, ghi chú, bảng, cả trên các layout. Kiểu chữ đổi sang Arial, Times New Roman hoặc Courier New nên máy khác mở không cần cài font cũ. Bản vẽ trộn nhiều bảng mã vẫn được; chữ đã là Unicode, `%%c`, `Ø20`, `2×3` giữ nguyên. Chương trình cho xem trước rồi mới hỏi, không lưu file, gõ `U` để hoàn tác. Chưa sửa chữ trong xref (mở file đó ra để sửa), tên layer và tên block; chữ quá ngắn, đọc kiểu nào cũng có nghĩa thì để nguyên; font mới có thể rộng hơn nên hãy xem lại khung tên và bảng.

  ![Sửa font: trước và sau](docs/sua-font.png)

- **Thống kê block (không cần AI):** nút *Thống kê block* trên ribbon hoặc gõ `TKBLOCK`. Chọn **Tất cả block trong bản vẽ**, hoặc Enter để chọn một hay nhiều block / đối tượng rồi Enter (chọn sẵn trước khi bấm nút cũng được): đếm theo tên block (dynamic block tính theo tên gốc), đối tượng khác theo loại. Chọn xuất *Bảng CAD*, *Excel* hoặc *Cả hai*. Bảng CAD: bấm điểm đặt (góc trên bên trái), nhập chiều cao chữ; bảng có STT, hình block, tên, số lượng và dòng tổng. Excel: chọn chỗ lưu, file tự mở. Vẽ bảng là một bước, gõ `U` để hoàn tác.
- **Mở Steve AI:** mở cửa sổ Claude Code / ChatGPT Codex / Antigravity đã nối sẵn với CAD, có thể chọn kèm một skill (ví dụ `cong-3d`).
- **Sang NTD (không cần AI):** nút *Sang NTD* trên ribbon hoặc gõ `CHUYENNTD`. Chọn file trắc ngang `.tkd` hoặc `.tdtn` (TDT), chương trình chuyển sang file NTD để nạp vào ADSCivil, nằm trong thư mục `<tên>_NTD` cạnh file gốc, rồi hiện hộp thoại kết quả. File `.tkd` có tên cọc, lý trình và các điểm mặt đất tự nhiên; mọi cọc đi thẳng (file không có góc chuyển hướng), không có mã địa vật, và cao độ thiết kế, rãnh, hố ga, cống trong file không đưa vào NTD.
- **Trong ZWCAD / AutoCAD:** tab ribbon **Steve AI**, hoặc gõ lệnh `AI` (mở ngay trợ lý), `STEVEAI` (chọn trợ lý), `STEVEAI-SKILL` (chạy skill), `AI-CONG-3D`, `SUAFONT` (sửa font tiếng Việt), `TKBLOCK` (thống kê block), `CHUYENNTD` (file trắc ngang sang NTD), `STEVECAD` (trang Thiết lập trong khung chat). Lệnh được nạp tự động mỗi khi mở CAD.
- **Cập nhật:** menu **⋯ → Kiểm tra bản mới** trong khung chat (lệnh `STEVEAI-UPDATE`) kiểm tra, tải (đối chiếu SHA-256) và cài bản mới ngay trong khung chat; cài xong đóng hẳn CAD rồi mở lại.
- Shortcut **Steve AI** trong Start menu mở cửa sổ AI ngoài CAD.

## Trợ lý AI hỗ trợ

| Trợ lý | Cần gì | Ghi chú |
|---|---|---|
| **Claude Desktop** | [Claude Desktop](https://claude.ai/download), đăng nhập | Hỗ trợ cả bản Microsoft Store và bản cài thường |
| **Claude Code** | Claude Code, tài khoản Claude Pro/Max | Nối ở phạm vi user, dùng được ở mọi thư mục. Lần đầu mở mà chưa đăng nhập, công cụ mở trang đăng ký của Claude trong Chrome (hoặc trình duyệt mặc định), một lần duy nhất. |
| **ChatGPT (Codex)** | **Codex CLI** (công cụ tự cài bằng bộ cài chính thức của OpenAI, không cần winget hay Node.js: `irm https://chatgpt.com/codex/install.ps1 | iex`; lỗi thì thử npm. App Codex bản Microsoft Store không chạy được từ cửa sổ lệnh), đăng nhập tài khoản ChatGPT trả phí (Plus/Pro; gói Free không dùng được) | Mở thư mục làm việc `Steve-CAD-AI` trong Codex |
| **Antigravity (Gemini)** | Tài khoản **Google (Gmail)**. Công cụ tự cài bằng bộ cài chính thức của Google (`irm https://antigravity.google/cli/install.ps1 \| iex`), không cần winget hay Node.js | Dùng Gemini của Google (thay cho Gemini CLI, đã bỏ từ v1.13). Nối bằng `agy mcp add`, thư mục `Steve-CAD-AI` được đánh dấu tin cậy sẵn |

ChatGPT bản web không dùng được vì chỉ nhận MCP server từ xa qua HTTPS.

**Đăng nhập lần đầu bằng tiếng Việt:** màn hình đăng nhập, câu hỏi tin cậy thư mục và câu xin phép dùng công cụ của các trợ lý đều bằng tiếng Anh. Trong khung chat của CAD, một dòng chữ vàng ngay trên ô nhập dịch sang tiếng Việt và chỉ cần bấm gì. Mở trợ lý ở cửa sổ riêng thì lần đầu hiện hướng dẫn tiếng Việt trước khi mở.

## Công cụ làm gì trên máy

- **ZWCAD, AutoCAD, Revit:** chép Steve CAD MCP vào `%LOCALAPPDATA%\SteveCADConnect\server` và tạo môi trường Python riêng (thư viện `mcp`, `pywin32`, `pillow`, `ezdxf`, `pdfminer.six`, `pypdfium2`, `openpyxl`). Server chỉ nói chuyện với phần mềm trên máy (COM, add-in Revit), không gửi dữ liệu ra ngoài.
- **Python:** bản **Full** cài Python 3.12 đi kèm (bộ cài chính thức của python.org, kiểm chữ ký) và thư viện có sẵn, không tải gì. Bản thường dùng Python 3.10+ có trên máy; chưa có thì cài qua winget, máy không có winget thì tải bộ cài chính thức từ python.org. Lỗi cài thư viện được ghi ở `%LOCALAPPDATA%\SteveCADConnect\pip.log`.
- **Cho AI chạy script (tuỳ chọn, mặc định tắt):** ô *"cho AI chạy script Python"* bật tool `run_script` để AI xử lý hàng loạt. AI sẽ tự chạy mã trên máy, nên chỉ bật khi cần.
- **Đăng ký server** vào cấu hình của từng trợ lý AI đã chọn. Mọi file cấu hình được sao lưu trước khi sửa (`*.bak-<thời gian>`).
- **Tạo thư mục làm việc** `%USERPROFILE%\Steve-CAD-AI` với lời dặn cho AI (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`): luôn đọc bản vẽ thật bằng tool, hỏi trước khi xóa, lưu hoặc đóng bản vẽ.
- **ADSCivil 2026** (tùy chọn): chép trợ lý AI của bản 2027 sang và cho nó tự nạp khi khởi động (lệnh `ADSAI`). Chỉ xin quyền admin khi cần.
- **AutoCAD / Civil 3D:** plugin nằm ở `%APPDATA%\Autodesk\ApplicationPlugins\SteveAI.bundle`. Công cụ tự thêm 3 thư mục của Steve AI (`%LOCALAPPDATA%\SteveCADConnect`, `...\tool\chat\bin` và `SteveAI.bundle\Contents`) vào *Trusted Locations* để AutoCAD không hỏi bảo mật (*Load / Do not load*); AutoCAD sẽ nạp file chương trình trong các thư mục này mà không hỏi. Đồng ý cài là đồng ý việc này. Việc thêm diễn ra cả khi AutoCAD đang mở, và lệnh của Steve AI tự bổ sung lại mỗi lần AutoCAD nạp, nên lỡ bấm *Do not load* một lần thì lần mở sau vẫn chạy. Tắt trong ••• → Tùy chọn là gỡ ra.
- **Cài trợ lý AI:** máy chưa có trợ lý nào chạy được trong CAD thì nút *Cài trợ lý và kết nối* tải Claude Code, Codex hoặc Antigravity bạn chọn từ kho chính thức (winget, bộ cài chính thức của Anthropic và OpenAI, npm). Bạn tự đăng nhập tài khoản.
- **Miễn phí, không cần đăng ký:** cài xong dùng được ngay. Công cụ không gửi bản vẽ về máy chủ của Steve và không theo dõi việc sử dụng (báo lỗi là mục riêng, xem dưới).
- **Nút ADSCivil BIM:** giới thiệu ngắn về giải pháp; chỉ mở trang đăng ký dùng thử trong trình duyệt khi bạn bấm.
- **Cập nhật:** mỗi lần mở công cụ, và mỗi lần mở ZWCAD / ADSCivil / AutoCAD (tối đa 30 phút một lần), máy hỏi GitHub xem có bản mới không (không gửi thông tin cá nhân). Mở CAD mà có bản mới thì góc màn hình hiện khung nhỏ **Cập nhật ngay / Để sau**; tắt trong ••• → Tùy chọn → *Báo bản mới khi mở CAD*. Có bản mới thì hiện link ở góc trên; bấm **Cập nhật ngay** là xong, hoặc bật **Tự động cập nhật** trong ••• → Tùy chọn. File tải về phải khớp mã SHA-256 của GitHub mới được chạy.
- **Chia sẻ skill:** ••• → *Chia sẻ skill của tôi*. Công cụ đóng gói nguyên thư mục skill (kể cả file LISP, Excel, ảnh kèm theo, tối đa 5 MB), cho bạn xem trước, đồng ý giấy phép Apache 2.0 rồi mới gửi, kèm email và tên ghi công. Máy chủ kiểm tra mã SHA-256 rồi lưu vào Google Drive riêng của Steve và trả mã biên nhận; bản sao nằm ở `Steve-CAD-AI\skills-da-gui`. Steve duyệt và đưa vào bản cập nhật, có ghi công.
- **Báo lỗi ẩn danh (chỉ khi bạn đồng ý):** công cụ hỏi một lần. Chỉ gửi nội dung lỗi, vị trí trong mã, phiên bản Windows, CAD và công cụ; tên người dùng, tên máy, email, SĐT, đường dẫn và tên file được lọc bỏ trước khi gửi. Bật / tắt trong ••• → Tùy chọn.
- **Báo lỗi cho Steve:** nút *Báo lỗi* trên ribbon hoặc trong ⚙. Bạn xem đúng nội dung sẽ gửi (mô tả, email, thông tin chẩn đoán đã lọc tên, đường dẫn, email, SĐT) rồi mới bấm gửi; không kèm bản vẽ.
- **Đề xuất tính năng:** menu **•••** → **Đề xuất tính năng**. Nội dung bạn gõ và email được gửi tới Google Sheet của Steve Tran.
- **Uninstall** gỡ sạch tất cả: ngắt kết nối, tắt tự nạp, xóa server, shortcut và mục trong Settings → Apps. Riêng thư mục làm việc (có API key) được giữ lại.

## Dòng lệnh (cho IT, cài hàng loạt)

```bat
Steve-AI-Connect-Setup-v1.16.3.exe                                                   :: cai het, khong mo cong cu (bam dup cung vay)
Steve-AI-Connect-Setup-v1.16.3.exe -Connect                                          :: cai + ket noi, ghi nhat ky ra man hinh
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Connect                 :: moi CAD + moi tro ly co tren may
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Connect -Cad zwcad -Client codex,claude -Test
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Connect -Ads2026
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Connect -Cad zwcad -AllowScript   :: bat run_script
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Disconnect -Cad autocad
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -ListVersions             :: cac ban CAD da cai
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Launch adscivil          :: khoi dong, nhieu ban thi hoi chon
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Launch autocad -CadVersion 2024
powershell -ExecutionPolicy Bypass -File app\SteveCADConnect.ps1 -Uninstall
```

Không cần đăng ký tài khoản. Cài hàng loạt: thêm `-AcceptEula` khi người có quyền đã đọc và đồng ý [điều khoản sử dụng](app/dieu-khoan.txt); không có thì cửa sổ Steve AI Connect hỏi một lần khi mở.

## Xử lý sự cố

| Hiện tượng | Cách xử lý |
|---|---|
| Cài báo *"Cài thư viện Python thất bại"* hoặc *"Không cài được Python tự động"* | Máy chặn Internet tới kho thư viện Python (tường lửa, proxy). Cài lại bằng bản **`Steve-AI-Connect-Full-*.exe`**. Vẫn lỗi thì gửi ảnh hộp thoại và file `%LOCALAPPDATA%\SteveCADConnect\pip.log` cho hỗ trợ |
| Cài xong báo *"Chưa có phần mềm nào được chọn"* | Chạy lại file cài và tích ít nhất một phần mềm ở màn đầu tiên. Từ v1.12.0 lỗi Python không còn gây ra thông báo này |
| AI trả lời "không xem được màn hình", không thấy dòng gọi tool (`zwcad/...`, `adscivil/...`) | Thoát hẳn trợ lý AI rồi mở lại, mở cuộc trò chuyện mới. Codex: mở thư mục `Steve-CAD-AI`. Log lỗi Codex nằm ở `%USERPROFILE%\.codex\logs_2.sqlite` |
| Gemini CLI báo `403 ... free tier is not available` hoặc *"no longer supported for Gemini Code Assist for individuals"* | Từ v1.13 Steve AI Connect không dùng Gemini CLI nữa: Google phục vụ tài khoản cá nhân qua **Antigravity (Gemini)**. Cập nhật bản mới, chọn Antigravity rồi đăng nhập tài khoản Google |
| Kiểm tra báo "chưa đọc được bản vẽ" | Mở CAD và một bản vẽ, bấm Esc để thoát lệnh hoặc hộp thoại đang mở, rồi thử lại |
| ADSCivil: "Cannot reach ADSCivil" | Mở ADSCivil (không phải ZWCAD thường) và một bản vẽ |
| Mở nhiều phiên CAD cùng lúc | Server nối vào phiên mà Windows đăng ký trước. Nên chỉ mở một phiên |
| Gõ `AI` báo *Unknown command* | Đóng hẳn CAD rồi chạy lại file cài (Setup.exe) rồi mở lại CAD. Hoặc mở **Steve AI Connect** trong Start menu |
| AutoCAD hỏi *Load / Do not load* rồi lỡ bấm *Do not load*, gõ `AI` báo *bad function* | Đóng hẳn AutoCAD rồi mở lại: từ v1.13 Steve AI tự thêm thư mục của mình vào Trusted Locations nên không hỏi nữa. Nếu vẫn hỏi, bấm **Always Load** |
| AI báo CAD "bị chặn bởi hộp thoại" | Đóng hộp thoại đang mở trong CAD (ví dụ hộp thoại bản quyền của AutoCAD), rồi thử lại |
| Vẫn chưa được | Liên hệ **Steve Tran, 0987 779 228** |

## Cấu trúc

```
Steve AI Connect.cmd    bấm đúp để mở công cụ
Uninstall.cmd               gỡ toàn bộ
LICENSE, NOTICE             giấy phép Apache 2.0 và thông tin ghi nguồn
app/                        SteveCADConnect.ps1 (dòng lệnh), gui.ps1 (giao diện), core.ps1, SteveAI.ps1 (mở cửa sổ AI), cadmenu.ps1 (tab ribbon), revit.ps1
CAD/ZWCAD/                  lời dặn AI cho ZWCAD
CAD/AutoCAD/                lời dặn AI cho AutoCAD
CAD/Revit/                  lời dặn AI cho Revit
server/                     Steve CAD MCP (ZWCAD, AutoCAD), revit.py
revit/                      add-in Steve AI cho Revit (C#)
CAD/ADSCivil/               lời dặn AI, tự nạp ADSCivil 2026 (ads-ai-autoload.lsp, install-2026-autoload.ps1)
templates/                  lời dặn chung, SteveAI.lsp (lệnh AI, STEVEAI trong CAD)
chat/                       khung chat (SteveAIChat.exe) và plugin gắn vào ZWCAD (SteveAIPanel)
register/                   máy chủ nhận góp ý, báo lỗi, skill (Google Apps Script) và cách cài
build/                      build-exe.ps1 + SteveCADSetup.cs: đóng gói thành dist\Steve-AI-Connect-Setup-<version>.exe (-Full: dist\Steve-AI-Connect-Full-<version>.exe)
```

## Liên hệ

**Trung Nguyên** · 0987 779 228 · [Facebook](https://web.facebook.com/s.trantrungnguyen) · [github.com/steve-trantn](https://github.com/steve-trantn)

**Ứng dụng AI vào công việc của doanh nghiệp:** đào tạo AI, làm app theo yêu cầu, triển khai BIM hạ tầng. Steve AI Connect và S-Studio đều được làm theo cách này.

**Cùng tác giả:** [S-Studio](https://github.com/steve-trantn/Sstudio), xem và bàn giao mô hình IFC trên Windows, miễn phí: phủ ảnh bay lên địa hình, mặt cắt, đo đạc, xuất HTML 3D, kiểm IFC.

Báo lỗi hoặc góp ý: gọi trực tiếp, hoặc mở [Issue](https://github.com/steve-trantn/Steve-AI-Connect/issues) trên GitHub.

## Bản quyền và ghi nguồn

Steve AI Connect (gồm Steve AI và Steve CAD MCP trong thư mục `server/`) © 2026 **Steve Tran**, phát hành theo giấy phép [Apache 2.0](LICENSE).

Bạn được dùng miễn phí, sửa và chia sẻ lại, kể cả trong công việc thương mại, **với điều kiện ghi nguồn**: giữ nguyên file [NOTICE](NOTICE) trong mọi bản sao hoặc bản sửa, và ghi rõ tác giả khi giới thiệu. Dòng ghi nguồn có thể dán:

```text
Dựa trên Steve AI Connect của Steve Tran - https://github.com/steve-trantn/Steve-AI-Connect (giấy phép Apache 2.0).
```

Trong công cụ cũng có sẵn: **••• → Giới thiệu & ghi nguồn → Chép thông tin ghi nguồn**. Trích dẫn trong tài liệu, báo cáo: dùng nút **Cite this repository** ở trang GitHub (file [CITATION.cff](CITATION.cff)).

ZWCAD, AutoCAD, Revit, ADSCivil, Microsoft Office, Claude, ChatGPT, Gemini và Antigravity là thương hiệu của các chủ sở hữu tương ứng. Repo không chứa file nào của các phần mềm đó (kể cả `AdsMcpServer.exe` của ADSCivil); công cụ dùng bản đã cài trên máy người dùng.

## ☕ Ủng hộ

Công cụ miễn phí. Nếu nó giúp ích cho công việc của bạn, có thể mời Steve một ly cà phê, quét bằng MoMo hoặc app ngân hàng bất kỳ:

<img src="app/donate-qr.png" alt="QR ủng hộ Steve Tran" width="160">

Hoặc bạn có thể mua phần mềm ủng hộ mình, mình có bán những món này nhé hihi ^_^

- **Phần mềm:** ADSCivil BIM, ZWCAD, ADSCivil CDE, ADSCivil BIM Studio, ADSCivil IFC
- **Dịch vụ:** đào tạo BIM, thuê làm dự án BIM

Liên hệ **Steve Tran**, 0987 779 228. Cảm ơn bạn!
