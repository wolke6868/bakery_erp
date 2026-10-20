-- =============================================================================
-- bakery_erp – 0004_unique_catalog_names.sql
-- KHÔNG cho trùng tên trong danh mục (customers, products, ingredients, toppings),
-- trong cùng một cửa hàng, tính cả dòng đã ngừng dùng.
--
-- Quy tắc so trùng (giống hệt hàm nameKey trong app, lib/core/utils/vietnamese_text.dart):
--   - gộp nhiều khoảng trắng thành 1, bỏ khoảng trắng đầu/cuối;
--   - không phân biệt hoa thường;
--   - CÓ phân biệt dấu ("An" khác "Ân").
--
-- Vì sao dùng lower(... collate "und-x-icu"):
--   lower() bình thường đổi chữ hoa theo cài đặt ngôn ngữ (locale) của máy chủ
--   database. Locale thường xử lý đúng chữ có dấu, nhưng phụ thuộc hệ điều hành
--   của máy chủ. Collation ICU "und-x-icu" dùng bảng chữ chuẩn Unicode, cho kết quả
--   giống hệt hàm toLowerCase() của app trên mọi máy chủ. Nếu máy chủ không có ICU,
--   lệnh tạo index sẽ báo lỗi và KHÔNG tạo gì (đã bọc transaction) – an toàn.
--
-- CÁCH CHẠY (SQL Editor của Supabase), làm lần lượt từng phần:
--   Phần 1: bôi đen phần 1, bấm Run → kiểm tra lower() xử lý đúng chữ có dấu.
--   Phần 2: bôi đen phần 2, bấm Run → liệt kê tên đang trùng. Có dòng nào thì
--           đổi tên / xóa bớt cho hết trùng rồi chạy lại phần 2 tới khi trống.
--   Phần 3: bôi đen phần 3, bấm Run → tạo unique index.
-- =============================================================================


-- ----------------------------------------------------------------------------
-- PHẦN 1: Kiểm tra lower() với chữ có dấu tiếng Việt.
-- Mong đợi: cột "icu" = 'ảnh đào ước ơn ỹ â ê ô ư đ'. Cột "mac_dinh" chỉ để tham khảo.
-- ----------------------------------------------------------------------------
select
  lower('ẢNH ĐÀO ƯỚC ƠN Ỹ Â Ê Ô Ư Đ') as mac_dinh,
  lower('ẢNH ĐÀO ƯỚC ƠN Ỹ Â Ê Ô Ư Đ' collate "und-x-icu") as icu,
  lower('ẢNH ĐÀO ƯỚC ƠN Ỹ Â Ê Ô Ư Đ' collate "und-x-icu") = 'ảnh đào ước ơn ỹ â ê ô ư đ' as icu_dung;


-- ----------------------------------------------------------------------------
-- PHẦN 2: Liệt kê các tên đang trùng (phải TRỐNG trước khi chạy phần 3).
-- ----------------------------------------------------------------------------
with names as (
  select 'customers'   as bang, store_id, name, is_active from public.customers
  union all
  select 'products'    as bang, store_id, name, is_active from public.products
  union all
  select 'ingredients' as bang, store_id, name, is_active from public.ingredients
  union all
  select 'toppings'    as bang, store_id, name, is_active from public.toppings
)
select
  n.bang,
  s.name as cua_hang,
  lower(btrim(regexp_replace(n.name, '\s+', ' ', 'g')) collate "und-x-icu") as ten_so_trung,
  count(*) as so_dong,
  string_agg(n.name || case when n.is_active then '' else ' (đã ngừng)' end, '  |  ') as cac_ten
from names n
join public.stores s on s.id = n.store_id
group by n.bang, s.name, n.store_id, ten_so_trung
having count(*) > 1
order by n.bang, cua_hang, ten_so_trung;


-- ----------------------------------------------------------------------------
-- PHẦN 3: Tạo unique index (chạy trong 1 transaction: lỗi thì không tạo gì).
-- ----------------------------------------------------------------------------
begin;

create unique index customers_store_name_key on public.customers
  (store_id, (lower(btrim(regexp_replace(name, '\s+', ' ', 'g')) collate "und-x-icu")));

create unique index products_store_name_key on public.products
  (store_id, (lower(btrim(regexp_replace(name, '\s+', ' ', 'g')) collate "und-x-icu")));

create unique index ingredients_store_name_key on public.ingredients
  (store_id, (lower(btrim(regexp_replace(name, '\s+', ' ', 'g')) collate "und-x-icu")));

create unique index toppings_store_name_key on public.toppings
  (store_id, (lower(btrim(regexp_replace(name, '\s+', ' ', 'g')) collate "und-x-icu")));

commit;
