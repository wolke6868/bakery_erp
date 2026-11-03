-- =============================================================================
-- bakery_erp – 0010_order_status_fields.sql
-- TRẠNG THÁI ĐƠN (bước 3.6):
--   - orders.delivered_at: thời điểm giao (ghi khi chuyển "Đã giao", xóa khi Hoàn tác).
--   - orders.status_note : lý do Treo / Hủy (không bắt buộc; xóa khi Mở lại / Khôi phục).
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app có nút chuyển trạng thái đơn. Không cần sửa /
-- deploy lại powersync/sync-streams.yaml (đã dùng SELECT * FROM orders → cột mới tự đồng bộ).
-- =============================================================================

begin;

alter table public.orders
  add column delivered_at timestamptz,
  add column status_note text;

commit;
