-- =============================================================================
-- bakery_erp – supabase/seed/demo_seed.sql
-- DỮ LIỆU MẪU cho bản demo và ảnh chụp màn hình README (tiệm bánh tét).
--
-- Cách chạy: dán TOÀN BỘ file vào Supabase SQL Editor (quyền postgres) và bấm Run.
-- Hướng dẫn chi tiết + cách khôi phục: docs/demo_data.md.
--
-- Cần có sẵn tài khoản demo@example.com trong Authentication (đã tạo).
--
-- CHẠY LẠI ĐƯỢC NHIỀU LẦN: mỗi lần chạy xóa SẠCH dữ liệu của cửa hàng "Tiệm Bánh Nhà Làm"
-- (cửa hàng do demo@example.com tạo) rồi tạo lại. KHÔNG đụng cửa hàng khác. Cả file chạy trong
-- 1 transaction: lỗi ở đâu thì không có gì thay đổi.
--
-- Mốc thời gian của dữ liệu mẫu (giờ Việt Nam, UTC+7):
--   Đợt cuối năm  – Hoàn thành  – giao 20/12/2026
--   Tết đợt 1     – Đang giao   – giao 30/01/2027
--   Tết đợt 2     – Nấu bánh    – giao 03/02/2027
--   Tết đợt 3     – Lên đơn     – giao 06/02/2027
-- (ngày giờ là dữ liệu cố định, không đổi theo ngày chạy file.)
-- Mọi tên, SĐT (0900 1234 xx), địa chỉ trong file đều là GIẢ.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 0. Chuẩn bị: tìm người dùng demo, tìm / tạo cửa hàng
-- -----------------------------------------------------------------------------
create temp table _demo (user_id uuid, store_id uuid) on commit drop;
insert into _demo values (null, null);

do $$
declare
  v_user  uuid;
  v_store uuid;
  v_code  text;
  v_name  constant text := 'Tiệm Bánh Nhà Làm';
begin
  select id into v_user from auth.users where email = 'demo@example.com';
  if v_user is null then
    raise exception 'Không tìm thấy tài khoản demo@example.com trong Authentication. Hãy tạo tài khoản này trước.';
  end if;

  -- Bảo đảm có hồ sơ (trigger đăng ký thường đã tạo sẵn), đặt tên hiển thị.
  insert into public.profiles (id, display_name) values (v_user, 'Chủ tiệm')
  on conflict (id) do update set display_name = 'Chủ tiệm';

  select id into v_store from public.stores where name = v_name and created_by = v_user order by created_at limit 1;
  if v_store is null then
    loop
      v_code := private.random_code(6);
      exit when not exists (select 1 from public.stores where code = v_code);
    end loop;
    insert into public.stores (name, code, created_by) values (v_name, v_code, v_user) returning id into v_store;
  end if;

  update _demo set user_id = v_user, store_id = v_store;
end $$;

create function pg_temp.sid() returns uuid language sql stable as $$ select store_id from _demo $$;
create function pg_temp.uid() returns uuid language sql stable as $$ select user_id from _demo $$;
create function pg_temp.cus(p text) returns uuid language sql stable as
  $$ select id from public.customers where store_id = pg_temp.sid() and name = p $$;
create function pg_temp.ing(p text) returns uuid language sql stable as
  $$ select id from public.ingredients where store_id = pg_temp.sid() and name = p $$;
create function pg_temp.prod(p text) returns uuid language sql stable as
  $$ select id from public.products where store_id = pg_temp.sid() and name = p $$;
create function pg_temp.top(p text) returns uuid language sql stable as
  $$ select id from public.toppings where store_id = pg_temp.sid() and name = p $$;
create function pg_temp.bat(p text) returns uuid language sql stable as
  $$ select id from public.batches where store_id = pg_temp.sid() and name = p $$;

-- -----------------------------------------------------------------------------
-- 1. Xóa sạch dữ liệu cũ của cửa hàng này (đúng thứ tự khóa ngoại)
-- -----------------------------------------------------------------------------
delete from public.cooking_round_items  where store_id = pg_temp.sid();
delete from public.cooking_rounds       where store_id = pg_temp.sid();
delete from public.purchase_batches     where store_id = pg_temp.sid();
delete from public.purchase_items       where store_id = pg_temp.sid();
delete from public.purchases            where store_id = pg_temp.sid();
delete from public.batch_expenses       where store_id = pg_temp.sid();
delete from public.payments             where store_id = pg_temp.sid();
delete from public.order_item_toppings  where store_id = pg_temp.sid();
delete from public.order_items          where store_id = pg_temp.sid();
delete from public.orders               where store_id = pg_temp.sid();
delete from public.batches              where store_id = pg_temp.sid();
delete from public.topping_ingredients  where store_id = pg_temp.sid();
delete from public.product_ingredients  where store_id = pg_temp.sid();
delete from public.semi_components      where store_id = pg_temp.sid();
delete from public.toppings             where store_id = pg_temp.sid();
delete from public.products             where store_id = pg_temp.sid();
delete from public.ingredients          where store_id = pg_temp.sid();
delete from public.customers            where store_id = pg_temp.sid();
delete from public.store_members        where store_id = pg_temp.sid();

-- -----------------------------------------------------------------------------
-- 2. Thành viên: demo là chủ quán đã duyệt
-- -----------------------------------------------------------------------------
insert into public.store_members (store_id, user_id, display_name, store_name, role, status)
values (pg_temp.sid(), pg_temp.uid(), 'Chủ tiệm', 'Tiệm Bánh Nhà Làm', 'owner', 'approved');

-- -----------------------------------------------------------------------------
-- 3. Danh mục: nguyên liệu, vật tư, bán thành phẩm
-- -----------------------------------------------------------------------------
-- (tên, loại, đơn vị gốc, đơn vị mua, hệ số, 1 mẻ ra bao nhiêu, ghim)
insert into public.ingredients (store_id, name, kind, base_unit, purchase_unit, purchase_factor, batch_yield, is_pinned)
select pg_temp.sid(), v.name, v.kind, v.base_unit, v.purchase_unit, v.purchase_factor, v.batch_yield, v.pinned
from (values
  ('Nếp',            'raw',       'g',   'kg',   1000::numeric, null::numeric, true),
  ('Đậu xanh',       'raw',       'g',   'kg',   1000,          null,          false),
  ('Thịt ba rọi',    'raw',       'g',   'kg',   1000,          null,          false),
  ('Nước cốt dừa',   'raw',       'ml',  'lít',  1000,          null,          false),
  ('Đường',          'raw',       'g',   'kg',   1000,          null,          false),
  ('Muối',           'raw',       'g',   'kg',   1000,          null,          false),
  ('Chuối sứ',       'raw',       'quả', 'nải',  12,            null,          false),
  ('Trứng muối',     'raw',       'quả', 'hộp',  10,            null,          false),
  ('Lá chuối',       'packaging', 'lá',  'bó',   50,            null,          false),
  ('Dây buộc',       'packaging', 'sợi', 'cuộn', 100,           null,          false),
  ('Nếp xào',        'semi',      'g',   null,   null,          5000,          false),
  ('Nhân đậu xanh',  'semi',      'g',   null,   null,          2200,          false)
) as v(name, kind, base_unit, purchase_unit, purchase_factor, batch_yield, pinned);

-- Công thức 1 MẺ bán thành phẩm (theo đơn vị gốc của thành phần)
insert into public.semi_components (store_id, semi_id, component_id, quantity)
select pg_temp.sid(), pg_temp.ing(v.semi), pg_temp.ing(v.comp), v.qty
from (values
  ('Nếp xào',       'Nếp',          5000::numeric),
  ('Nếp xào',       'Nước cốt dừa', 2000),
  ('Nếp xào',       'Muối',         50),
  ('Nhân đậu xanh', 'Đậu xanh',     2000),
  ('Nhân đậu xanh', 'Đường',        300),
  ('Nhân đậu xanh', 'Muối',         20)
) as v(semi, comp, qty);

-- -----------------------------------------------------------------------------
-- 4. Danh mục: bánh + công thức (cho 1 cái), topping
-- -----------------------------------------------------------------------------
insert into public.products (store_id, name, price, description)
values
  (pg_temp.sid(), 'Bánh tét nhân đậu',   150000, 'Nếp dẻo, nhân đậu xanh và thịt ba rọi'),
  (pg_temp.sid(), 'Bánh tét nhân chuối', 120000, 'Nếp nước cốt dừa, nhân chuối sứ'),
  (pg_temp.sid(), 'Bánh tét thập cẩm',   220000, 'Đậu xanh, thịt ba rọi, trứng muối'),
  (pg_temp.sid(), 'Bánh chưng',          180000, 'Gói lá chuối, nhân đậu xanh và thịt');

insert into public.product_ingredients (store_id, product_id, ingredient_id, quantity)
select pg_temp.sid(), pg_temp.prod(v.product), pg_temp.ing(v.ingredient), v.qty
from (values
  ('Bánh tét nhân đậu',   'Nếp xào',       500::numeric),
  ('Bánh tét nhân đậu',   'Nhân đậu xanh', 200),
  ('Bánh tét nhân đậu',   'Thịt ba rọi',   100),
  ('Bánh tét nhân đậu',   'Lá chuối',      4),
  ('Bánh tét nhân đậu',   'Dây buộc',      2),
  ('Bánh tét nhân chuối', 'Nếp xào',       450),
  ('Bánh tét nhân chuối', 'Chuối sứ',      1),
  ('Bánh tét nhân chuối', 'Lá chuối',      4),
  ('Bánh tét nhân chuối', 'Dây buộc',      2),
  ('Bánh tét thập cẩm',   'Nếp xào',       600),
  ('Bánh tét thập cẩm',   'Nhân đậu xanh', 250),
  ('Bánh tét thập cẩm',   'Thịt ba rọi',   150),
  ('Bánh tét thập cẩm',   'Trứng muối',    1),
  ('Bánh tét thập cẩm',   'Lá chuối',      5),
  ('Bánh tét thập cẩm',   'Dây buộc',      3),
  ('Bánh chưng',          'Nếp',           600),
  ('Bánh chưng',          'Nhân đậu xanh', 250),
  ('Bánh chưng',          'Thịt ba rọi',   150),
  ('Bánh chưng',          'Lá chuối',      6),
  ('Bánh chưng',          'Dây buộc',      2)
) as v(product, ingredient, qty);

insert into public.toppings (store_id, name, price)
values
  (pg_temp.sid(), 'Thêm trứng muối',    15000),
  (pg_temp.sid(), 'Viết chữ chúc Tết',  10000);

insert into public.topping_ingredients (store_id, topping_id, ingredient_id, quantity)
values (pg_temp.sid(), pg_temp.top('Thêm trứng muối'), pg_temp.ing('Trứng muối'), 1);

-- -----------------------------------------------------------------------------
-- 5. Khách hàng (10 người, thông tin GIẢ)
-- -----------------------------------------------------------------------------
insert into public.customers (store_id, name, phone, address)
values
  (pg_temp.sid(), 'Chị Ngọc Anh',    '0900123401', '45/6 Nguyễn Thị Thập, P. Tân Phú, Quận 7, TP.HCM'),
  (pg_temp.sid(), 'Anh Minh Khôi',   '0900123402', '128 Lê Văn Việt, TP. Thủ Đức, TP.HCM'),
  (pg_temp.sid(), 'Cô Thu Hà',       '0900123403', '12 Phan Văn Trị, P.5, Quận Gò Vấp, TP.HCM'),
  (pg_temp.sid(), 'Chú Văn Tài',     '0900123404', '210 Cách Mạng Tháng Tám, P.10, Quận 3, TP.HCM'),
  (pg_temp.sid(), 'Chị Bảo Trân',    '0900123405', '33 Huỳnh Tấn Phát, Nhà Bè, TP.HCM'),
  (pg_temp.sid(), 'Anh Quốc Huy',    '0900123406', '77 Nguyễn Oanh, Quận Gò Vấp, TP.HCM'),
  (pg_temp.sid(), 'Cô Mỹ Linh',      '0900123407', '9 Trường Chinh, Quận Tân Bình, TP.HCM'),
  (pg_temp.sid(), 'Chị Thanh Thảo',  '0900123408', '56 Lê Quang Định, Quận Bình Thạnh, TP.HCM'),
  (pg_temp.sid(), 'Anh Đức Thịnh',   '0900123409', '301 Điện Biên Phủ, Quận Bình Thạnh, TP.HCM'),
  (pg_temp.sid(), 'Công ty An Phát', '0900123410', 'Lô B2, KCN Tân Bình, Quận Tân Phú, TP.HCM');

-- -----------------------------------------------------------------------------
-- 6. Đợt bánh (4 màu khác nhau: xanh dương, xanh lá, hồng, vàng)
-- -----------------------------------------------------------------------------
insert into public.batches (store_id, name, status, expected_delivery_date, note, color_index, completed_at, created_at)
values
  (pg_temp.sid(), 'Đợt cuối năm', 'completed',  date '2026-12-20', 'Đợt thử trước Tết, khách quen',  0, timestamptz '2026-12-20 18:00:00+07', timestamptz '2026-12-09 08:00:00+07'),
  (pg_temp.sid(), 'Tết đợt 1',    'delivering', date '2027-01-30', 'Giao sớm cho khách ở xa',         1, null,                                 timestamptz '2027-01-10 08:00:00+07'),
  (pg_temp.sid(), 'Tết đợt 2',    'cooking',    date '2027-02-03', null,                              4, null,                                 timestamptz '2027-01-14 08:00:00+07'),
  (pg_temp.sid(), 'Tết đợt 3',    'collecting', date '2027-02-06', 'Đợt cuối trước Tết',              9, null,                                 timestamptz '2027-01-20 08:00:00+07');

-- -----------------------------------------------------------------------------
-- 7. Đơn hàng: định nghĩa vào bảng tạm rồi ghi vào bảng thật
-- -----------------------------------------------------------------------------
create temp table _ord (
  k            text primary key,
  id           uuid not null default gen_random_uuid(),
  code         text not null,
  customer     text not null,
  batch        text,
  status       text not null,
  method       text not null,
  shipper      text,
  due_date     date,
  due_time     text,
  note         text,
  late         boolean not null default false,
  created_at   timestamptz not null,
  delivered_at timestamptz
) on commit drop;

insert into _ord (k, code, customer, batch, status, method, shipper, due_date, due_time, note, late, created_at, delivered_at)
values
  -- Đợt cuối năm (Hoàn thành): 5 đơn, tất cả Đã giao
  ('b1a', 'DH-261210-K7M', 'Chị Ngọc Anh',    'Đợt cuối năm', 'delivered', 'delivery', 'Anh Hùng', date '2026-12-20', '08:00', 'Giao trước 9h sáng',          false, timestamptz '2026-12-10 09:15:00+07', timestamptz '2026-12-20 08:20:00+07'),
  ('b1b', 'DH-261211-Q4P', 'Anh Minh Khôi',   'Đợt cuối năm', 'delivered', 'pickup',   null,       date '2026-12-20', '10:00', null,                           false, timestamptz '2026-12-11 14:30:00+07', timestamptz '2026-12-20 10:10:00+07'),
  ('b1c', 'DH-261212-X2R', 'Cô Thu Hà',       'Đợt cuối năm', 'delivered', 'delivery', 'Anh Hùng', date '2026-12-20', '14:00', 'Gói giấy đỏ biếu Tết',       false, timestamptz '2026-12-12 10:00:00+07', timestamptz '2026-12-20 14:30:00+07'),
  ('b1d', 'DH-261212-H9T', 'Chú Văn Tài',     'Đợt cuối năm', 'delivered', 'pickup',   null,       date '2026-12-20', '11:30', null,                           false, timestamptz '2026-12-12 16:45:00+07', timestamptz '2026-12-20 11:40:00+07'),
  ('b1e', 'DH-261213-W5N', 'Chị Bảo Trân',    'Đợt cuối năm', 'delivered', 'delivery', 'Anh Hùng', date '2026-12-20', '15:00', 'Viết chữ trên giấy đỏ',      false, timestamptz '2026-12-13 20:10:00+07', timestamptz '2026-12-20 15:20:00+07'),
  -- Tết đợt 1 (Đang giao): 7 đơn, 5 giao tận nơi + 2 khách tới lấy
  ('t1a', 'DH-270112-A3F', 'Anh Quốc Huy',    'Tết đợt 1', 'delivered',         'delivery', 'Anh Hùng', date '2027-01-30', '08:30', 'Giao trước 9h sáng',             false, timestamptz '2027-01-12 09:00:00+07', timestamptz '2027-01-30 08:50:00+07'),
  ('t1b', 'DH-270113-C8L', 'Cô Mỹ Linh',      'Tết đợt 1', 'delivered',         'delivery', 'Anh Hùng', date '2027-01-30', '09:30', 'Gói giấy đỏ biếu Tết',          false, timestamptz '2027-01-13 11:20:00+07', timestamptz '2027-01-30 09:40:00+07'),
  ('t1c', 'DH-270113-D6V', 'Cô Mỹ Linh',      'Tết đợt 1', 'delivered',         'delivery', 'Anh Hùng', date '2027-01-30', '09:30', 'Đơn thứ hai, giao cùng chuyến',  false, timestamptz '2027-01-13 11:40:00+07', timestamptz '2027-01-30 09:40:00+07'),
  ('t1d', 'DH-270114-E2J', 'Chị Thanh Thảo',  'Tết đợt 1', 'awaiting_delivery', 'delivery', 'Anh Hùng', date '2027-01-30', '14:00', null,                              false, timestamptz '2027-01-14 19:30:00+07', null),
  ('t1e', 'DH-270115-G7B', 'Anh Đức Thịnh',   'Tết đợt 1', 'awaiting_delivery', 'delivery', 'Anh Hùng', date '2027-01-30', '16:00', 'Gọi trước khi giao',            false, timestamptz '2027-01-15 08:40:00+07', null),
  ('t1f', 'DH-270115-M4S', 'Chú Văn Tài',     'Tết đợt 1', 'awaiting_delivery', 'pickup',   null,       date '2027-01-30', '10:00', 'Khách tự tới lấy',              false, timestamptz '2027-01-15 15:10:00+07', null),
  ('t1g', 'DH-270116-Y9Z', 'Công ty An Phát', 'Tết đợt 1', 'awaiting_delivery', 'pickup',   null,       date '2027-01-30', '13:00', 'Xuất hóa đơn cho công ty',      false, timestamptz '2027-01-16 10:00:00+07', null),
  -- Tết đợt 2 (Nấu bánh): 6 đơn (5 chính + 1 đặt thêm)
  ('t2a', 'DH-270118-P3K', 'Chị Ngọc Anh',    'Tết đợt 2', 'new', 'delivery', null, date '2027-02-03', '09:00', null,                                   false, timestamptz '2027-01-18 09:30:00+07', null),
  ('t2b', 'DH-270119-R5D', 'Anh Minh Khôi',   'Tết đợt 2', 'new', 'pickup',   null, date '2027-02-03', '15:00', null,                                   false, timestamptz '2027-01-19 13:00:00+07', null),
  ('t2c', 'DH-270119-T8H', 'Cô Thu Hà',       'Tết đợt 2', 'new', 'delivery', null, date '2027-02-03', '10:30', 'Gói giấy đỏ biếu Tết',               false, timestamptz '2027-01-19 17:20:00+07', null),
  ('t2d', 'DH-270120-V2X', 'Chị Bảo Trân',    'Tết đợt 2', 'new', 'delivery', null, date '2027-02-03', null,    null,                                   false, timestamptz '2027-01-20 21:00:00+07', null),
  ('t2e', 'DH-270121-N6C', 'Công ty An Phát', 'Tết đợt 2', 'new', 'pickup',   null, date '2027-02-03', '08:00', 'Quà Tết cho nhân viên',             false, timestamptz '2027-01-21 10:15:00+07', null),
  ('t2f', 'DH-270130-F4W', 'Chú Văn Tài',     'Tết đợt 2', 'new', 'delivery', null, date '2027-02-03', '16:00', 'Đặt thêm sau khi đã bắt đầu nấu',    true,  timestamptz '2027-01-30 10:00:00+07', null),
  -- Tết đợt 3 (Lên đơn): 4 đơn Mới
  ('t3a', 'DH-270125-J9Q', 'Anh Quốc Huy',    'Tết đợt 3', 'new', 'pickup',   null, date '2027-02-06', '09:00', null,                                   false, timestamptz '2027-01-25 08:50:00+07', null),
  ('t3b', 'DH-270126-L3E', 'Chị Thanh Thảo',  'Tết đợt 3', 'new', 'delivery', null, date '2027-02-06', '11:00', 'Viết chữ "Vạn sự như ý"',            false, timestamptz '2027-01-26 12:30:00+07', null),
  ('t3c', 'DH-270126-S7G', 'Chị Ngọc Anh',    'Tết đợt 3', 'new', 'delivery', null, date '2027-02-06', null,    null,                                   false, timestamptz '2027-01-26 18:00:00+07', null),
  ('t3d', 'DH-270127-B5U', 'Cô Thu Hà',       'Tết đợt 3', 'new', 'delivery', null, date '2027-02-06', '14:30', null,                                   false, timestamptz '2027-01-27 09:45:00+07', null),
  -- 2 đơn Mới CHƯA GÁN ĐỢT, hẹn cuối tháng 1/2027
  ('u1',  'DH-270122-Z2A', 'Anh Đức Thịnh',   null,        'new', 'delivery', null, date '2027-01-29', '14:00', 'Chung cư, gọi trước khi lên',         false, timestamptz '2027-01-22 16:00:00+07', null),
  ('u2',  'DH-270124-U8M', 'Anh Minh Khôi',   null,        'new', 'pickup',   null, date '2027-01-31', '10:00', null,                                   false, timestamptz '2027-01-24 11:30:00+07', null);

insert into public.orders (
  id, store_id, code, customer_id, batch_id, status, delivery_method, delivery_address, shipper_name,
  due_date, due_time, note, is_late_addition, created_by, created_by_name, created_at, delivered_at
)
select
  o.id, pg_temp.sid(), o.code, c.id, b.id, o.status, o.method,
  case when o.method = 'delivery' then c.address end,
  o.shipper, o.due_date, o.due_time, o.note, o.late, pg_temp.uid(), 'Chủ tiệm', o.created_at, o.delivered_at
from _ord o
join public.customers c on c.store_id = pg_temp.sid() and c.name = o.customer
left join public.batches b on b.store_id = pg_temp.sid() and b.name = o.batch;

-- -----------------------------------------------------------------------------
-- 8. Dòng bánh + topping (giá = giá bảng giá, trừ dòng ghi giá riêng)
-- -----------------------------------------------------------------------------
create temp table _line (
  id      uuid not null default gen_random_uuid(),
  ord     text not null,
  product text not null,
  qty     integer not null,
  price   bigint,            -- null = lấy giá bảng giá; có số = GIÁ RIÊNG
  note    text,
  top     text,              -- tên topping (nếu có), 1 phần cho mỗi bánh
  top_qty integer not null default 1
) on commit drop;

insert into _line (ord, product, qty, price, note, top)
values
  -- Đợt cuối năm
  ('b1a', 'Bánh tét nhân đậu',   10, null,   null,                  null),
  ('b1a', 'Bánh tét nhân chuối',  5, null,   null,                  null),
  ('b1b', 'Bánh tét thập cẩm',    6, null,   null,                  'Thêm trứng muối'),
  ('b1c', 'Bánh chưng',           8, null,   'Gói giấy đỏ',         null),
  ('b1d', 'Bánh tét nhân đậu',    6, null,   null,                  null),
  ('b1d', 'Bánh tét nhân chuối',  4, null,   null,                  null),
  ('b1e', 'Bánh chưng',           2, null,   null,                  'Viết chữ chúc Tết'),
  -- Tết đợt 1
  ('t1a', 'Bánh tét nhân đậu',    8, null,   null,                  null),
  ('t1a', 'Bánh tét thập cẩm',    4, null,   null,                  'Thêm trứng muối'),
  ('t1b', 'Bánh chưng',          10, null,   'Gói giấy đỏ',         null),
  ('t1c', 'Bánh tét nhân chuối',  6, null,   null,                  null),
  ('t1d', 'Bánh tét nhân đậu',   12, null,   null,                  null),
  ('t1e', 'Bánh tét thập cẩm',   10, null,   null,                  'Thêm trứng muối'),
  ('t1f', 'Bánh tét nhân đậu',   10, null,   null,                  null),
  ('t1f', 'Bánh tét nhân chuối',  5, null,   null,                  null),
  ('t1g', 'Bánh tét nhân đậu',   30, 140000, 'Giá riêng cho công ty', null),
  -- Tết đợt 2
  ('t2a', 'Bánh tét nhân đậu',   10, null,   null,                  null),
  ('t2a', 'Bánh tét nhân chuối',  5, null,   null,                  null),
  ('t2b', 'Bánh tét thập cẩm',    8, null,   null,                  'Thêm trứng muối'),
  ('t2c', 'Bánh chưng',          12, null,   'Gói giấy đỏ',         null),
  ('t2d', 'Bánh tét nhân đậu',    6, null,   null,                  null),
  ('t2d', 'Bánh tét nhân chuối',  6, null,   null,                  null),
  ('t2e', 'Bánh tét nhân đậu',   20, 140000, 'Giá riêng cho công ty', null),
  ('t2f', 'Bánh tét thập cẩm',    4, null,   null,                  null),
  -- Tết đợt 3
  ('t3a', 'Bánh tét nhân đậu',   15, null,   null,                  null),
  ('t3b', 'Bánh tét nhân chuối', 10, null,   null,                  'Viết chữ chúc Tết'),
  ('t3c', 'Bánh tét thập cẩm',    5, null,   null,                  'Thêm trứng muối'),
  ('t3d', 'Bánh chưng',           6, null,   null,                  null),
  -- Chưa gán đợt
  ('u1',  'Bánh tét nhân đậu',    5, null,   null,                  null),
  ('u1',  'Bánh tét nhân chuối',  3, null,   null,                  null),
  ('u2',  'Bánh tét thập cẩm',    3, null,   null,                  null);

insert into public.order_items (id, store_id, order_id, product_id, product_name, unit_price, quantity, note, created_at)
select l.id, pg_temp.sid(), o.id, p.id, p.name, coalesce(l.price, p.price), l.qty, l.note, o.created_at
from _line l
join _ord o on o.k = l.ord
join public.products p on p.store_id = pg_temp.sid() and p.name = l.product;

insert into public.order_item_toppings (store_id, order_item_id, topping_id, topping_name, unit_price, quantity, created_at)
select pg_temp.sid(), l.id, t.id, t.name, t.price, l.top_qty, o.created_at
from _line l
join _ord o on o.k = l.ord
join public.toppings t on t.store_id = pg_temp.sid() and t.name = l.top
where l.top is not null;

-- -----------------------------------------------------------------------------
-- 9. Thanh toán (tiền mặt / chuyển khoản)
-- -----------------------------------------------------------------------------
create temp table _pay (ord text, amount bigint, paid_at timestamptz, method text, note text) on commit drop;

insert into _pay (ord, amount, paid_at, method, note)
values
  -- Đợt cuối năm: trả đủ tất cả
  ('b1a', 1000000, timestamptz '2026-12-10 09:20:00+07', 'cash',     'Cọc'),
  ('b1a', 1100000, timestamptz '2026-12-20 08:20:00+07', 'transfer', 'Thu đủ khi giao'),
  ('b1b', 1410000, timestamptz '2026-12-19 10:00:00+07', 'transfer', null),
  ('b1c', 1440000, timestamptz '2026-12-20 14:30:00+07', 'cash',     'Thu đủ khi giao'),
  ('b1d',  700000, timestamptz '2026-12-12 18:00:00+07', 'transfer', 'Cọc'),
  ('b1d',  680000, timestamptz '2026-12-20 11:40:00+07', 'cash',     'Thu đủ khi lấy'),
  ('b1e',  380000, timestamptz '2026-12-19 20:00:00+07', 'transfer', null),
  -- Tết đợt 1
  ('t1a', 2140000, timestamptz '2027-01-28 09:00:00+07', 'transfer', null),
  ('t1b', 1800000, timestamptz '2027-01-30 09:40:00+07', 'cash',     'Thu đủ khi giao'),
  ('t1c',  720000, timestamptz '2027-01-30 09:40:00+07', 'cash',     'Thu đủ khi giao'),
  ('t1d', 1800000, timestamptz '2027-01-27 20:00:00+07', 'transfer', null),
  ('t1e',  705000, timestamptz '2027-01-26 10:00:00+07', 'cash',     'Cọc 30%'),
  ('t1f', 1050000, timestamptz '2027-01-26 11:00:00+07', 'transfer', 'Cọc 50%'),
  -- Tết đợt 2
  ('t2a', 1050000, timestamptz '2027-01-20 10:00:00+07', 'transfer', 'Cọc 50%'),
  ('t2b',  564000, timestamptz '2027-01-21 09:30:00+07', 'cash',     'Cọc 30%'),
  ('t2d', 1620000, timestamptz '2027-01-22 21:00:00+07', 'transfer', null),
  ('t2e', 1400000, timestamptz '2027-01-23 10:00:00+07', 'transfer', 'Cọc 50%'),
  -- Tết đợt 3
  ('t3a',  675000, timestamptz '2027-01-28 09:00:00+07', 'cash',     'Cọc 30%');

insert into public.payments (store_id, order_id, amount, paid_at, method, note, created_by, created_by_name, created_at)
select pg_temp.sid(), o.id, p.amount, p.paid_at, p.method, p.note, pg_temp.uid(), 'Chủ tiệm', p.paid_at
from _pay p
join _ord o on o.k = p.ord;

-- -----------------------------------------------------------------------------
-- 10. Lượt nấu
-- -----------------------------------------------------------------------------
create temp table _round (
  id uuid not null default gen_random_uuid(),
  batch text not null, rno integer not null, cooked_at timestamptz not null, note text
) on commit drop;

insert into _round (batch, rno, cooked_at, note)
values
  ('Đợt cuối năm', 1, timestamptz '2026-12-17 15:00:00+07', null),
  ('Đợt cuối năm', 2, timestamptz '2026-12-18 15:00:00+07', null),
  ('Tết đợt 1',    1, timestamptz '2027-01-27 15:00:00+07', null),
  ('Tết đợt 1',    2, timestamptz '2027-01-28 15:00:00+07', null),
  ('Tết đợt 2',    1, timestamptz '2027-01-29 16:00:00+07', 'Nồi đầu tiên');

insert into public.cooking_rounds (id, store_id, batch_id, round_no, cooked_at, note, created_at)
select r.id, pg_temp.sid(), pg_temp.bat(r.batch), r.rno, r.cooked_at, r.note, r.cooked_at from _round r;

insert into public.cooking_round_items (store_id, cooking_round_id, product_id, quantity, created_at)
select pg_temp.sid(), r.id, pg_temp.prod(v.product), v.qty, r.cooked_at
from (values
  ('Đợt cuối năm', 1, 'Bánh tét nhân đậu',   10), ('Đợt cuối năm', 1, 'Bánh tét nhân chuối', 5),
  ('Đợt cuối năm', 1, 'Bánh tét thập cẩm',    3), ('Đợt cuối năm', 1, 'Bánh chưng',          5),
  ('Đợt cuối năm', 2, 'Bánh tét nhân đậu',    6), ('Đợt cuối năm', 2, 'Bánh tét nhân chuối', 4),
  ('Đợt cuối năm', 2, 'Bánh tét thập cẩm',    3), ('Đợt cuối năm', 2, 'Bánh chưng',          5),
  ('Tết đợt 1',    1, 'Bánh tét nhân đậu',   35), ('Tết đợt 1',    1, 'Bánh tét nhân chuối', 6),
  ('Tết đợt 1',    1, 'Bánh tét thập cẩm',    8), ('Tết đợt 1',    1, 'Bánh chưng',          5),
  ('Tết đợt 1',    2, 'Bánh tét nhân đậu',   25), ('Tết đợt 1',    2, 'Bánh tét nhân chuối', 5),
  ('Tết đợt 1',    2, 'Bánh tét thập cẩm',    6), ('Tết đợt 1',    2, 'Bánh chưng',          5),
  -- Tết đợt 2: khoảng 60% (43 / 71 bánh)
  ('Tết đợt 2',    1, 'Bánh tét nhân đậu',   22), ('Tết đợt 2',    1, 'Bánh tét nhân chuối', 7),
  ('Tết đợt 2',    1, 'Bánh tét thập cẩm',    7), ('Tết đợt 2',    1, 'Bánh chưng',          7)
) as v(batch, rno, product, qty)
join _round r on r.batch = v.batch and r.rno = v.rno;

-- -----------------------------------------------------------------------------
-- 11. Phiếu đi chợ (số lượng theo ĐƠN VỊ MUA; purchase_factor lấy từ nguyên liệu lúc mua)
--   P1: Đợt cuối năm (mua đủ, dư nhẹ)
--   P2: PHIẾU CHUNG Tết đợt 1 + Tết đợt 2 (nếp, nước cốt dừa, đường, muối)
--   P3: riêng Tết đợt 1 (đậu, thịt, chuối, trứng muối, lá, dây)
--   P4: riêng Tết đợt 2 – DỞ DANG (mới mua đậu xanh, thịt ba rọi)
-- -----------------------------------------------------------------------------
create temp table _purchase (
  k text primary key, id uuid not null default gen_random_uuid(), purchased_at timestamptz not null, note text
) on commit drop;

insert into _purchase (k, purchased_at, note)
values
  ('P1', timestamptz '2026-12-15 07:30:00+07', 'Đi chợ đợt cuối năm'),
  ('P2', timestamptz '2027-01-24 07:00:00+07', 'Mua chung cho Tết đợt 1 và đợt 2: nếp, nước cốt dừa, đường, muối'),
  ('P3', timestamptz '2027-01-26 07:00:00+07', 'Mua cho Tết đợt 1'),
  ('P4', timestamptz '2027-01-29 07:30:00+07', 'Mua dở cho Tết đợt 2, còn thiếu lá, dây, chuối, trứng muối');

insert into public.purchases (id, store_id, purchased_at, note, created_at)
select id, pg_temp.sid(), purchased_at, note, purchased_at from _purchase;

insert into public.purchase_items (store_id, purchase_id, ingredient_id, quantity, purchase_factor, total_price, created_at)
select pg_temp.sid(), p.id, i.id, v.qty, i.purchase_factor, v.total, p.purchased_at
from (values
  -- P1: đơn giá nếp 25.000/kg, đậu 45.000/kg, thịt 150.000/kg, nước cốt dừa 60.000/lít, ...
  ('P1', 'Nếp',          22::numeric,  550000::bigint),
  ('P1', 'Đậu xanh',      7,           315000),
  ('P1', 'Thịt ba rọi',   4.5,         675000),
  ('P1', 'Nước cốt dừa',  7,           420000),
  ('P1', 'Đường',         1,            25000),
  ('P1', 'Muối',          1,            10000),
  ('P1', 'Chuối sứ',      1,            40000),
  ('P1', 'Trứng muối',    2,           120000),
  ('P1', 'Lá chuối',      4,           120000),
  ('P1', 'Dây buộc',      1,            20000),
  -- P2: giá nhích lên so với tháng 12
  ('P2', 'Nếp',          88,          2288000),
  ('P2', 'Nước cốt dừa', 30,          1860000),
  ('P2', 'Đường',         5,           130000),
  ('P2', 'Muối',          1.5,          15000),
  -- P3
  ('P3', 'Đậu xanh',     17,           782000),
  ('P3', 'Thịt ba rọi',  10,          1550000),
  ('P3', 'Chuối sứ',      1,            45000),
  ('P3', 'Trứng muối',    3,           186000),
  ('P3', 'Lá chuối',      9,           279000),
  ('P3', 'Dây buộc',      3,            60000),
  -- P4 (dở dang)
  ('P4', 'Đậu xanh',     12,           552000),
  ('P4', 'Thịt ba rọi',   7.5,        1162500)
) as v(pk, ingredient, qty, total)
join _purchase p on p.k = v.pk
join public.ingredients i on i.store_id = pg_temp.sid() and i.name = v.ingredient;

insert into public.purchase_batches (store_id, purchase_id, batch_id, created_at)
select pg_temp.sid(), p.id, pg_temp.bat(v.batch), p.purchased_at
from (values
  ('P1', 'Đợt cuối năm'),
  ('P2', 'Tết đợt 1'), ('P2', 'Tết đợt 2'),
  ('P3', 'Tết đợt 1'),
  ('P4', 'Tết đợt 2')
) as v(pk, batch)
join _purchase p on p.k = v.pk;

-- -----------------------------------------------------------------------------
-- 12. Chi phí khác của đợt
-- -----------------------------------------------------------------------------
insert into public.batch_expenses (store_id, batch_id, name, amount)
values
  (pg_temp.sid(), pg_temp.bat('Đợt cuối năm'), 'Gas',            450000),
  (pg_temp.sid(), pg_temp.bat('Đợt cuối năm'), 'Củi',            300000),
  (pg_temp.sid(), pg_temp.bat('Tết đợt 1'),    'Gas',            500000),
  (pg_temp.sid(), pg_temp.bat('Tết đợt 1'),    'Túi/hộp đựng',   150000),
  (pg_temp.sid(), pg_temp.bat('Tết đợt 2'),    'Gas',            300000);

-- "Công nấu" 1.200.000 CHIA cho Tết đợt 1 và Tết đợt 2 theo SỐ BÁNH đơn hợp lệ, giống cách app chia:
-- mỗi phần làm tròn xuống, phần lẻ dồn vào đợt nhiều bánh nhất (bằng nhau → đợt đứng trước).
with cakes as (
  select b.id, b.name, coalesce(sum(i.quantity), 0)::numeric as n
  from public.batches b
  left join public.orders o on o.batch_id = b.id and o.status not in ('on_hold', 'cancelled')
  left join public.order_items i on i.order_id = o.id
  where b.store_id = pg_temp.sid() and b.name in ('Tết đợt 1', 'Tết đợt 2')
  group by b.id, b.name
),
shares as (
  select id, name, n, floor(1200000 * n / sum(n) over ())::bigint as share from cakes
),
final as (
  select id, share, 1200000 - sum(share) over () as rest,
         row_number() over (order by n desc, name asc) as rn
  from shares
)
insert into public.batch_expenses (store_id, batch_id, name, amount)
select pg_temp.sid(), id, 'Công nấu (chia 2 đợt)', share + case when rn = 1 then rest else 0 end from final;

-- -----------------------------------------------------------------------------
-- 13. Kiểm tra nhanh trước khi lưu: sai số liệu nào thì báo lỗi và HỦY TOÀN BỘ
-- -----------------------------------------------------------------------------
do $$
declare
  v_store uuid := pg_temp.sid();
  v_n     integer;
begin
  select count(*) into v_n from public.orders where store_id = v_store;
  if v_n <> 24 then raise exception 'Mong đợi 24 đơn, thực tế % (tên khách / đợt trong file bị lệch?)', v_n; end if;

  select count(*) into v_n from public.order_items where store_id = v_store;
  if v_n <> (select count(*) from _line) then raise exception 'Thiếu dòng bánh (tên bánh trong file bị lệch?)'; end if;

  select count(*) into v_n from public.payments where store_id = v_store;
  if v_n <> (select count(*) from _pay) then raise exception 'Thiếu lần thanh toán'; end if;

  select count(*) into v_n from public.cooking_round_items where store_id = v_store;
  if v_n <> 20 then raise exception 'Mong đợi 20 dòng lượt nấu, thực tế %', v_n; end if;

  select count(*) into v_n from public.purchase_items where store_id = v_store;
  if v_n <> 22 then raise exception 'Mong đợi 22 dòng phiếu đi chợ, thực tế %', v_n; end if;

  -- Không đơn nào bị trả quá tổng tiền.
  select count(*) into v_n
  from public.orders o
  where o.store_id = v_store
    and coalesce((select sum(p.amount) from public.payments p where p.order_id = o.id), 0) >
        coalesce((select sum(i.quantity * (i.unit_price + coalesce(
                    (select sum(t.unit_price * t.quantity) from public.order_item_toppings t where t.order_item_id = i.id), 0)))
                  from public.order_items i where i.order_id = o.id), 0);
  if v_n > 0 then raise exception '% đơn bị trả dư tiền', v_n; end if;
end $$;

commit;

-- =============================================================================
-- TỔNG KẾT (chỉ để bạn xem; không sửa dữ liệu)
-- =============================================================================
with s as (
  select id from public.stores
  where name = 'Tiệm Bánh Nhà Làm'
    and created_by = (select id from auth.users where email = 'demo@example.com')
  order by created_at limit 1
),
order_total as (
  select o.id, o.batch_id, o.status, o.store_id,
         (select coalesce(sum(i.quantity * (i.unit_price + coalesce(
            (select sum(t.unit_price * t.quantity) from public.order_item_toppings t where t.order_item_id = i.id), 0))), 0)
            from public.order_items i where i.order_id = o.id) as total,
         (select coalesce(sum(i.quantity), 0) from public.order_items i where i.order_id = o.id) as cakes
  from public.orders o where o.store_id = (select id from s)
),
per_batch as (
  select b.id, b.name, b.status, b.expected_delivery_date as giao,
         count(ot.id) filter (where ot.status not in ('on_hold', 'cancelled')) as don,
         coalesce(sum(ot.cakes) filter (where ot.status not in ('on_hold', 'cancelled')), 0) as banh,
         coalesce(sum(ot.total) filter (where ot.status not in ('on_hold', 'cancelled')), 0) as doanh_thu,
         coalesce((select sum(pi.total_price) from public.purchase_items pi
                    join public.purchase_batches pb on pb.purchase_id = pi.purchase_id
                   where pb.batch_id = b.id
                     and (select count(*) from public.purchase_batches x where x.purchase_id = pb.purchase_id) = 1), 0) as phieu_rieng,
         coalesce((select sum(e.amount) from public.batch_expenses e where e.batch_id = b.id), 0) as chi_phi_khac
  from public.batches b
  left join order_total ot on ot.batch_id = b.id
  where b.store_id = (select id from s)
  group by b.id, b.name, b.status, b.expected_delivery_date
)
select 1 as stt, 'Danh mục' as nhom, 'Khách hàng' as ten, (select count(*) from public.customers where store_id = (select id from s))::text as so_lieu
union all select 2, 'Danh mục', 'Bánh',       (select count(*) from public.products    where store_id = (select id from s))::text
union all select 3, 'Danh mục', 'Nguyên liệu / vật tư / bán thành phẩm', (select count(*) from public.ingredients where store_id = (select id from s))::text
union all select 4, 'Danh mục', 'Topping',    (select count(*) from public.toppings    where store_id = (select id from s))::text
union all select 5, 'Đơn hàng', 'Tổng số đơn', (select count(*) from order_total)::text
union all select 6, 'Đơn hàng', 'Chưa gán đợt', (select count(*) from order_total where batch_id is null)::text
union all
select 10 + row_number() over (order by giao), 'Đợt: ' || name || ' (' || status || ', giao ' || to_char(giao, 'DD/MM/YYYY') || ')',
       'Đơn / bánh / doanh thu',
       don || ' đơn · ' || banh || ' bánh · ' || to_char(doanh_thu, 'FM999G999G999') || ' đ'
from per_batch
union all
select 20 + row_number() over (order by giao), 'Đợt: ' || name,
       'Phiếu đi chợ RIÊNG / chi phí khác (đã chia)',
       to_char(phieu_rieng, 'FM999G999G999') || ' đ / ' || to_char(chi_phi_khac, 'FM999G999G999') || ' đ'
from per_batch
union all
select 30, 'Phiếu đi chợ CHUNG (app tự chia cho 2 đợt)', 'Tết đợt 1 + Tết đợt 2',
       to_char(coalesce((select sum(pi.total_price) from public.purchase_items pi
                          join public.purchases p on p.id = pi.purchase_id
                         where p.store_id = (select id from s)
                           and (select count(*) from public.purchase_batches x where x.purchase_id = p.id) > 1), 0), 'FM999G999G999') || ' đ'
order by stt;
