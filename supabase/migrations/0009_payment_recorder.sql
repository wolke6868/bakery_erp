-- =============================================================================
-- bakery_erp – 0009_payment_recorder.sql
-- NGƯỜI THU TIỀN cho mỗi lần thanh toán (bước 3.5): payments.created_by +
-- created_by_name (lưu sẵn tên để hiển thị khi offline, giống orders).
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app có mục "Thanh toán". Không cần sửa /
-- deploy lại powersync/sync-streams.yaml (đã dùng SELECT * FROM payments → cột mới tự
-- đồng bộ).
-- =============================================================================

begin;

alter table public.payments
  add column created_by uuid references public.profiles (id) on delete set null default auth.uid(),
  add column created_by_name text;

commit;
