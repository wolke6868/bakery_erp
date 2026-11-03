-- =============================================================================
-- bakery_erp – 0011_batch_completed_at.sql
-- NGÀY HOÀN THÀNH ĐỢT (bước 6.1 – Báo cáo tháng): batches.completed_at (UTC, null được).
-- - App ghi completed_at = bây giờ khi đợt chuyển sang "Hoàn thành", xóa (null) khi lùi khỏi
--   Hoàn thành.
-- - Báo cáo tháng: đợt thuộc tháng của NGÀY GIAO DỰ KIẾN; không có thì theo ngày Hoàn thành
--   (giờ Việt Nam); chưa có cả hai → "Chưa xác định tháng".
-- - Điền sẵn cho các đợt ĐANG Hoàn thành bằng updated_at (gần đúng nhất có thể).
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app 6.1 (app ghi cột completed_at – chưa có cột thì
-- server từ chối thay đổi "Hoàn thành"). Không cần sửa / deploy lại powersync/sync-streams.yaml
-- (đã dùng SELECT * FROM batches → cột mới tự đồng bộ).
-- =============================================================================

begin;

alter table public.batches
  add column completed_at timestamptz;

update public.batches
   set completed_at = updated_at
 where status = 'completed'
   and completed_at is null;

commit;
