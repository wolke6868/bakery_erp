# Dữ liệu demo

Bộ dữ liệu mẫu cho bản demo và ảnh chụp màn hình README: cửa hàng **Tiệm Bánh Nhà Làm** (bánh tét, bánh chưng) với 10 khách, 4 loại bánh, 4 đợt và 24 đơn. Mọi tên, số điện thoại (0900 1234 xx) và địa chỉ đều là giả.

File: [supabase/seed/demo_seed.sql](../supabase/seed/demo_seed.sql)

## Chạy lần đầu

1. Vào Supabase, mục Authentication, tạo người dùng `demo@example.com` (đặt mật khẩu theo ý bạn; README đang ghi `Demo2026!`).
2. Mở SQL Editor (đăng nhập quyền postgres mặc định), dán TOÀN BỘ nội dung file `demo_seed.sql` rồi bấm Run.
3. Kết quả cuối cùng là bảng tổng kết (số khách, bánh, đơn theo đợt, doanh thu từng đợt, tiền đi chợ và chi phí khác). Đối chiếu với bảng dưới.
4. Đăng nhập app bằng `demo@example.com` và chọn cửa hàng "Tiệm Bánh Nhà Làm".

Nếu thiếu tài khoản `demo@example.com`, file báo lỗi rõ ràng và không thay đổi gì.

## Khôi phục dữ liệu demo

Chạy lại đúng file `demo_seed.sql`. File chạy được nhiều lần:

- Xóa sạch dữ liệu của cửa hàng "Tiệm Bánh Nhà Làm" do `demo@example.com` tạo (mọi đơn, đợt, phiếu đi chợ, thanh toán, danh mục, thành viên), rồi tạo lại từ đầu.
- Giữ nguyên cửa hàng và mã cửa hàng. Không đụng tới cửa hàng khác.
- Cả file chạy trong 1 transaction: lỗi ở đâu thì không có gì thay đổi.
- Dữ liệu thay đổi sẽ đồng bộ xuống máy. Nếu máy đang mở app thì tải lại trang sau vài giây.

Muốn khôi phục định kỳ, đặt lịch chạy file này (ví dụ Supabase `pg_cron`) hoặc chạy tay khi cần.

## Dữ liệu gồm gì

| Đợt | Trạng thái | Ngày giao | Đơn | Ghi chú |
|---|---|---|---|---|
| Đợt cuối năm | Hoàn thành | 20/12/2026 | 5 (41 bánh) | Tất cả Đã giao và trả đủ, mua đủ nguyên liệu, 2 lượt nấu đủ số. Lời dương rõ ràng |
| Tết đợt 1 | Đang giao | 30/01/2027 | 7 (95 bánh) | 5 giao tận nơi + 2 khách tới lấy, 1 khách có 2 đơn. 3 đơn Đã giao, 4 đơn Chờ giao (1 trả đủ, cọc 30%, cọc 50%, 1 chưa trả) |
| Tết đợt 2 | Nấu bánh | 03/02/2027 | 6 (71 bánh) | Có 1 đơn đặt thêm. 1 lượt nấu khoảng 60%. Phiếu đi chợ dở dang (mới mua đậu xanh, thịt ba rọi) |
| Tết đợt 3 | Lên đơn | 06/02/2027 | 4 | Đơn Mới, 1 đơn đã cọc |
| (chưa gán đợt) | | cuối 01/2027 | 2 | Đơn Mới chưa gán đợt |

Các điểm đáng xem khi chụp ảnh:

- Phiếu đi chợ CHUNG cho Tết đợt 1 và Tết đợt 2 (nếp, nước cốt dừa, đường, muối): app tự chia tiền cho 2 đợt theo lượng cần.
- Chi phí "Công nấu (chia 2 đợt)" 1.200.000 đ chia theo số bánh: Tết đợt 1 nhận 686.747 đ, Tết đợt 2 nhận 513.253 đ.
- Dòng giá riêng: Công ty An Phát đặt bánh tét nhân đậu giá 140.000 đ (giá bảng 150.000 đ).
- Bán thành phẩm "Nếp xào" và "Nhân đậu xanh" có công thức theo mẻ, vật tư (lá chuối, dây buộc) tách nhóm riêng trong danh sách đi chợ.
- Nguyên liệu "Nếp" được ghim (đứng đầu, in đậm).

## Lưu ý

- Ngày giờ trong dữ liệu là CỐ ĐỊNH (tháng 12/2026 đến tháng 2/2027), không đổi theo ngày chạy. Đơn hẹn trong tương lai nên chưa hiện "quá hẹn".
- Danh mục có sẵn trong file: 12 nguyên liệu (gồm vật tư và 2 bán thành phẩm), 4 bánh, 2 topping.
- File dùng quyền postgres nên bỏ qua RLS. Không chạy file này với tài khoản người dùng thường.
- File chưa được chạy thử trong repo này. Chạy lần đầu nên xem bảng tổng kết cuối file; nếu số đơn hay số dòng lệch, file tự báo lỗi và hủy toàn bộ.
