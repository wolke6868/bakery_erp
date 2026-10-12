# bakery_erp – Hướng dẫn cho Claude Code

## 1. Luật làm việc (BẮT BUỘC)
- Người dùng không rành code. Luôn trả lời bằng tiếng Việt, ngắn gọn, dễ hiểu.
- Chỉ làm ĐÚNG phạm vi bước được yêu cầu. Không tự làm thêm tính năng, không tự sửa file ngoài phạm vi.
- Cuối mỗi bước luôn báo: (1) các file đã tạo/sửa, (2) cách kiểm tra kết quả bằng thao tác bấm.
- Trước khi cài package mới hoặc thay đổi cấu trúc database: nêu lý do và hỏi trước.
- KHÔNG BAO GIỜ đưa secret (service_role key, mật khẩu, token) vào code hoặc commit. Phía app chỉ dùng anon/publishable key.
- Không tự chạy git push, không chạy lệnh xóa dữ liệu khi chưa được đồng ý.
- Khi một bước chạy được, đề nghị commit với message tiếng Anh ngắn gọn.

## 2. Sản phẩm
App quản lý tiệm bánh cho NHIỀU cửa hàng. Mỗi cửa hàng có nhiều nhân viên. Luồng chính:
Khách → Đơn hàng → gom vào Đợt bánh → tính nguyên liệu cần mua → nhập phiếu đi chợ + chi phí khác → lời/lỗ theo Đợt và theo tháng.

## 3. Công nghệ
- Flutter Web, dùng dạng PWA (Android Chrome + iPhone/iPad Safari "Thêm vào MH chính"). Giao diện ưu tiên điện thoại.
- Supabase: Postgres, Auth (email + mật khẩu), RLS bật cho mọi bảng.
- PowerSync: offline-first (dữ liệu lưu cục bộ, tự đồng bộ khi có mạng). Xung đột: bản ghi sau cùng thắng.
- go_router (StatefulShellRoute.indexedStack), provider, intl (vi_VN, tiền VND).
- Font: Inter đóng gói sẵn trong assets/fonts/inter (có tiếng Việt), là font mặc định của theme. KHÔNG dùng package google_fonts (để chạy offline).
- Build web: `dart run tool/build_web.dart` (build release không dùng CDN + sinh service worker sw.js để mở lại app khi mất mạng). Chạy thử: `dart run tool/serve_web.dart` → http://localhost:8080.
- Kiến trúc feature-first: lib/core/..., lib/features/<tên>/{data, models, screens, widgets}.
- Khóa chính dạng UUID tạo phía app (cần cho offline).
- Mọi bảng nghiệp vụ có store_id. RLS: chỉ thành viên ĐÃ DUYỆT của cửa hàng mới đọc/ghi được.
- Mọi bảng có created_at, updated_at. Đơn hàng lưu người tạo (created_by).

## 4. Nghiệp vụ
### 4.1 Cửa hàng & người dùng
- Mỗi người có tài khoản riêng. Một người có thể thuộc nhiều cửa hàng (chọn cửa hàng đang làm việc).
- Người tạo cửa hàng là chủ quán. Cửa hàng có mã cửa hàng; nhân viên nhập mã để xin tham gia, chủ quán bấm duyệt.
- Thành viên đã duyệt không bị giới hạn quyền.

### 4.2 Danh mục
- Khách hàng: tên, SĐT, địa chỉ. Mọi đơn bắt buộc có khách.
- Bánh: tên, giá bán, mô tả. Nguyên liệu: tên, đơn vị tính.
- Công thức (BOM): lượng nguyên liệu cho 1 bánh.
- Topping: tên, giá cộng thêm, kèm lượng nguyên liệu tiêu hao (topping cũng có BOM).

### 4.3 Đơn hàng
- Đơn gồm nhiều dòng bánh. Mỗi dòng: bánh gốc, số lượng, giá (sửa được cho bánh đặt riêng), ghi chú riêng, danh sách topping.
- Hình thức nhận: giao tận nơi / khách tới lấy. Địa chỉ giao lấy từ khách. Tên người giao (không bắt buộc). Không có phí ship.
- Trạng thái đơn: Mới → Chờ giao → Đã giao; ngoài ra có Treo và Hủy. Đơn Treo vẫn sửa/xóa được (tiền cọc xử lý ngoài app).
- Đơn có thể gán Đợt ngay khi tạo, hoặc tạo trước rồi gom vào Đợt sau. Một đơn chỉ thuộc 1 Đợt.

### 4.4 Thanh toán
- Lưu từng lần trả: ngày, số tiền, hình thức (tiền mặt / chuyển khoản).
- Trạng thái thanh toán tự tính: Chưa trả / Đã cọc / Đã trả đủ.

### 4.5 Đợt bánh
- Trạng thái: Lên đơn → Nấu bánh → Đang giao → Hoàn thành.
- Đơn thêm vào khi Đợt đã từ "Nấu bánh" trở đi được tự gắn cờ "Đơn đặt thêm" (hiển thị màu cam).
- Bớt đơn: chuyển Treo/Hủy, không xóa cứng.
- Lượt nấu: mỗi Đợt có nhiều lượt nấu, mỗi lượt ghi số lượng từng loại bánh. Bảng "Còn thiếu" = tổng đặt − tổng đã nấu, theo loại bánh.
- Khi Đợt chuyển "Đang giao": hiện danh sách đơn cần giao, có nhãn Giao tận nơi / Khách tới lấy.

### 4.6 Đi chợ & lời lỗ
- Bảng "Cần mua": tổng nguyên liệu theo BOM (bánh + topping) của các đơn hợp lệ trong Đợt.
- Phiếu đi chợ: các dòng nguyên liệu với số lượng mua thực tế + tổng tiền → đơn giá thực tế. Một phiếu gắn được nhiều Đợt; tiền chia cho từng Đợt theo tỷ lệ lượng nguyên liệu cần. Một Đợt có thể có nhiều phiếu (mua bổ sung khi có đơn đặt thêm).
- Không theo dõi tồn kho. Mua dư vẫn tính hết vào chi phí Đợt, hiển thị riêng dòng "Hao hụt / dư" = tiền mua − giá vốn theo công thức.
- Chi phí khác của Đợt: người dùng tự nhập tên + số tiền.
- Lời/lỗ Đợt = doanh thu đơn hợp lệ − tiền đi chợ − chi phí khác. Tách 3 dòng: Đơn chính / Đơn đặt thêm / Tổng (chi phí chia theo giá vốn công thức của từng nhóm).

### 4.7 Báo cáo & chia sẻ
- Báo cáo tháng: doanh thu, lợi nhuận, bánh bán chạy.
- Chia sẻ thông tin đơn và danh sách đi chợ qua Zalo (dạng chữ hoặc ảnh, qua menu chia sẻ của máy).

## 5. Giao diện chính (4 tab)
Đơn hàng | Đợt bánh | Khách hàng | Menu & Cài đặt (bánh, nguyên liệu, công thức, topping, cửa hàng, thành viên).

## 6. Lộ trình
0. Chuẩn bị (Git, GitHub, file này) ← ĐANG LÀM
1. Nền móng: Supabase + PowerSync, đăng nhập, cửa hàng, duyệt thành viên. Làm bản thử offline trên Safari & Chrome trước.
2. Danh mục
3. Đơn hàng + thanh toán
4. Đợt bánh + lượt nấu + giao bánh
5. Đi chợ + lời lỗ
6. Báo cáo + chia sẻ Zalo
7. Kiểm thử + đưa web lên mạng
8. (Tùy chọn) Lên đơn từ tin nhắn Zalo
