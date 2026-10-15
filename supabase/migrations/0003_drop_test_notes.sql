-- =============================================================================
-- bakery_erp – 0003_drop_test_notes.sql
-- Xóa bảng test_notes của bản thử offline (spike, đã bỏ khỏi app ở bước 1.7a).
--
-- THỨ TỰ BẮT BUỘC:
--   1. Triển khai powersync/sync-streams.yaml MỚI (không còn luồng test_notes)
--      trên PowerSync Dashboard trước.
--   2. Sau đó mới chạy file này. Nếu làm ngược lại, PowerSync sẽ báo lỗi vì
--      cấu hình đồng bộ vẫn trỏ tới bảng không còn tồn tại.
--
-- Các chính sách RLS của bảng bị xóa theo. Publication "powersync" tạo bằng
-- FOR ALL TABLES nên tự bỏ bảng này, không cần lệnh thêm.
-- =============================================================================

begin;

drop table if exists public.test_notes;

commit;
