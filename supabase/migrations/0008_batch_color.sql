-- =============================================================================
-- bakery_erp – 0008_batch_color.sql
-- MÀU ĐỢT: chỉ số màu trong bảng màu pastel của app (lib/core/theme/batch_palette.dart).
-- null = đợt cũ chưa chọn màu → app hiển thị màu suy ra ổn định từ id đợt; sửa đợt thì lưu
-- màu thật. Tạo đợt mới: app tự chọn màu chưa được dùng bởi các đợt chưa Hoàn thành.
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app có ô chọn màu đợt. Không cần sửa / deploy
-- lại powersync/sync-streams.yaml (đã dùng SELECT * FROM batches → cột mới tự đồng bộ).
-- =============================================================================

begin;

alter table public.batches
  add column color_index integer check (color_index >= 0);

commit;
