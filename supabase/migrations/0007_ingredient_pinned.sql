-- =============================================================================
-- bakery_erp – 0007_ingredient_pinned.sql
-- NGUYÊN LIỆU CHÍNH (ghim): luôn đứng đầu và in đậm trong mọi bảng tổng nguyên liệu
-- (Nguyên liệu dự kiến của Đợt, Thử tính, sau này Đi chợ / Báo cáo).
-- Chỉ có ý nghĩa với loại Nguyên liệu (raw) và Vật tư (packaging); app tự để false
-- cho Bán thành phẩm.
--
-- THỨ TỰ: chạy file này TRƯỚC khi dùng bản app có công tắc "Nguyên liệu chính".
-- Không cần sửa / deploy lại powersync/sync-streams.yaml (đã dùng SELECT * FROM
-- ingredients → cột mới tự đồng bộ).
-- =============================================================================

begin;

alter table public.ingredients
  add column is_pinned boolean not null default false;

commit;
