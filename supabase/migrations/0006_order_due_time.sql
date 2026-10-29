-- =============================================================================
-- bakery_erp – 0006_order_due_time.sql
-- Thêm GIỜ HẸN cho đơn hàng (ngày hẹn đã có sẵn: orders.due_date).
--
-- QUYẾT ĐỊNH ĐÃ CHỐT: ngày hẹn = ngày + giờ, đều không bắt buộc; giờ lưu dạng
-- "HH:mm" theo giờ Việt Nam (00:00 – 23:59).
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app có màn tạo / sửa đơn. Không cần sửa
-- powersync/sync-streams.yaml (đã dùng SELECT * FROM orders → cột mới tự đồng bộ).
-- =============================================================================

begin;

alter table public.orders
  add column due_time text
    check (due_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');

commit;
