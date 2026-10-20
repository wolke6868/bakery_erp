-- =============================================================================
-- bakery_erp – supabase/tests/rls_test.sql
-- Kiểm tra bảo mật (RLS) của 0001_init_schema.sql và trigger bán thành phẩm của 0005.
--
-- Cách chạy: dán TOÀN BỘ file vào Supabase SQL Editor (quyền postgres) và bấm Run.
-- Kết quả hiện thành bảng: STT | Tên test | Kết quả mong đợi | Kết quả | Chi tiết.
--
-- Cần 3 tài khoản có sẵn trong Authentication:
--   test1@bakery.local (A – chủ quán), test2@bakery.local (B – nhân viên),
--   test3@bakery.local (C – người ngoài).
--
-- KHÔNG để lại dữ liệu: mọi thao tác thử chạy trong một khối con, cuối cùng
-- tự gây lỗi để hoàn tác (rollback) toàn bộ. Chỉ kết quả được giữ lại trong
-- bảng tạm (tự mất khi đóng phiên).
--
-- Giả lập người dùng giống app gọi thật: đổi role sang authenticated và đặt
-- request.jwt.claims (sub = id người đó) để auth.uid() trả về đúng người.
-- =============================================================================

drop table if exists pg_temp.rls_test_results;
create temp table rls_test_results (
  no       serial,
  stt      text,
  test     text,
  expected text,
  pass     boolean,
  detail   text
);

do $$
declare
  v_a        uuid;
  v_b        uuid;
  v_c        uuid;
  v_store    uuid;
  v_store2   uuid;
  v_code     text;
  v_customer uuid;
  v_product  uuid;
  v_order    uuid;
  v_order2   uuid;
  v_order3   uuid;
  v_raw      uuid;
  v_pack     uuid;
  v_semi     uuid;
  v_semi2    uuid;
  v_purchase uuid;
  v_json     json;
  v_cnt      integer;
  v_cnt2     integer;
  v_rows     integer;
  v_ok       boolean;
  v_msg      text;
  v_state    text;
  v_text     text;
  v_text2    text;
  v_res      jsonb := '[]'::jsonb;
begin
  -- Tìm 3 tài khoản thử (chạy với quyền postgres).
  select id into v_a from auth.users where email = 'test1@bakery.local';
  select id into v_b from auth.users where email = 'test2@bakery.local';
  select id into v_c from auth.users where email = 'test3@bakery.local';

  if v_a is null or v_b is null or v_c is null then
    v_res := v_res || jsonb_build_object(
      'stt', '0', 'test', 'Chuẩn bị: tìm 3 tài khoản thử',
      'expected', 'Có đủ test1, test2, test3 @bakery.local',
      'pass', false,
      'detail', format('A=%s, B=%s, C=%s', v_a, v_b, v_c));
  else
    begin
      -- =====================================================================
      -- 1. A gọi create_store → A là owner đã duyệt
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
      execute 'set local role authenticated';

      v_store := public.create_store('Tiệm thử RLS');
      select role || '/' || status into v_text
      from public.store_members where store_id = v_store and user_id = v_a;
      select code into v_code from public.stores where id = v_store;

      v_res := v_res || jsonb_build_object(
        'stt', '1', 'test', 'A gọi create_store',
        'expected', 'A là owner/approved, thấy được mã cửa hàng',
        'pass', coalesce(v_text = 'owner/approved' and v_code is not null, false),
        'detail', format('vai trò/trạng thái: %s, mã: %s', v_text, v_code));

      -- =====================================================================
      -- 2. A thêm khách hàng, bánh, đơn hàng có dòng bánh
      -- =====================================================================
      v_ok := true; v_msg := null;
      begin
        insert into public.customers (store_id, name, phone)
        values (v_store, 'Khách thử', '0900000000') returning id into v_customer;
        insert into public.products (store_id, name, price)
        values (v_store, 'Bánh thử', 100000) returning id into v_product;
        insert into public.orders (store_id, code, customer_id, created_by_name)
        values (v_store, 'DH-260101-AAA', v_customer, 'A') returning id into v_order;
        insert into public.order_items (store_id, order_id, product_id, product_name, unit_price, quantity)
        values (v_store, v_order, v_product, 'Bánh thử', 100000, 2);
      exception when others then
        v_ok := false; v_msg := sqlerrm;
      end;
      select count(*) into v_cnt from public.order_items where order_id = v_order;

      v_res := v_res || jsonb_build_object(
        'stt', '2', 'test', 'A thêm khách, bánh, đơn có dòng bánh',
        'expected', 'Thêm được, đọc lại thấy 1 dòng bánh',
        'pass', v_ok and v_cnt = 1,
        'detail', coalesce(v_msg, format('số dòng bánh: %s', v_cnt)));

      -- =====================================================================
      -- 3. C (người ngoài) không đọc / thêm / sửa được dữ liệu cửa hàng A
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_c, 'role', 'authenticated')::text, true);

      select (select count(*) from public.stores where id = v_store)
           + (select count(*) from public.customers where store_id = v_store)
           + (select count(*) from public.orders where store_id = v_store)
           + (select count(*) from public.order_items where store_id = v_store)
           + (select count(*) from public.store_members where store_id = v_store)
        into v_cnt;
      v_res := v_res || jsonb_build_object(
        'stt', '3a', 'test', 'C đọc dữ liệu cửa hàng A',
        'expected', 'Không thấy dòng nào',
        'pass', v_cnt = 0,
        'detail', format('số dòng thấy được: %s', v_cnt));

      v_ok := false; v_state := null;
      begin
        insert into public.customers (store_id, name) values (v_store, 'Khách lạ của C');
      exception when others then
        v_ok := true; v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '3b', 'test', 'C tự điền store_id của A để thêm khách',
        'expected', 'Bị chặn (lỗi 42501)',
        'pass', v_ok and v_state = '42501',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      update public.customers set name = 'C sửa trộm' where store_id = v_store;
      get diagnostics v_rows = row_count;
      delete from public.orders where store_id = v_store;
      get diagnostics v_cnt = row_count;
      v_res := v_res || jsonb_build_object(
        'stt', '3c', 'test', 'C sửa / xóa dữ liệu cửa hàng A',
        'expected', '0 dòng bị sửa, 0 dòng bị xóa',
        'pass', v_rows = 0 and v_cnt = 0,
        'detail', format('sửa: %s dòng, xóa: %s dòng', v_rows, v_cnt));

      -- =====================================================================
      -- 4. B xin vào bằng mã → pending, thấy store_name, chưa đọc được dữ liệu
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_b, 'role', 'authenticated')::text, true);

      v_json := public.request_join_store(lower(v_code));  -- thử cả mã viết thường
      select status, store_name into v_text, v_text2
      from public.store_members where store_id = v_store and user_id = v_b;
      v_res := v_res || jsonb_build_object(
        'stt', '4a', 'test', 'B gọi request_join_store bằng mã',
        'expected', 'pending, thấy store_name "Tiệm thử RLS"',
        'pass', coalesce(v_json ->> 'status' = 'pending'
                         and v_json ->> 'store_name' = 'Tiệm thử RLS'
                         and v_text = 'pending' and v_text2 = 'Tiệm thử RLS', false),
        'detail', format('hàm trả về: %s; dòng của B: %s / %s', v_json, v_text, v_text2));

      select (select count(*) from public.stores where id = v_store)
           + (select count(*) from public.customers where store_id = v_store)
           + (select count(*) from public.orders where store_id = v_store)
        into v_cnt;
      v_ok := false;
      begin
        insert into public.customers (store_id, name) values (v_store, 'Khách của B (chờ duyệt)');
      exception when others then
        v_ok := true;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '4b', 'test', 'B (đang chờ duyệt) đọc / thêm dữ liệu',
        'expected', 'Không thấy dòng nào, thêm bị chặn',
        'pass', v_cnt = 0 and v_ok,
        'detail', format('thấy %s dòng, thêm bị chặn: %s', v_cnt, v_ok));

      -- =====================================================================
      -- 5. B không tự duyệt chính mình
      -- =====================================================================
      v_rows := null; v_msg := null;
      begin
        update public.store_members set status = 'approved'
        where store_id = v_store and user_id = v_b;
        get diagnostics v_rows = row_count;
      exception when others then
        v_rows := -1; v_msg := sqlerrm;
      end;
      select status into v_text from public.store_members where store_id = v_store and user_id = v_b;
      v_res := v_res || jsonb_build_object(
        'stt', '5', 'test', 'B tự đổi mình thành approved',
        'expected', 'Không đổi được, vẫn pending',
        'pass', coalesce(v_text = 'pending', false),
        'detail', format('số dòng đổi: %s, trạng thái sau: %s %s', v_rows, v_text, coalesce(v_msg, '')));

      -- =====================================================================
      -- 6. A duyệt B → B đọc và thêm được dữ liệu
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
      update public.store_members set status = 'approved'
      where store_id = v_store and user_id = v_b;
      get diagnostics v_rows = row_count;

      perform set_config('request.jwt.claims', json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
      select count(*) into v_cnt from public.customers where store_id = v_store;
      v_ok := true; v_msg := null;
      begin
        insert into public.customers (store_id, name) values (v_store, 'Khách do B thêm');
      exception when others then
        v_ok := false; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '6', 'test', 'A duyệt B, B đọc và thêm dữ liệu',
        'expected', 'A duyệt được 1 dòng; B thấy khách, thêm được khách',
        'pass', v_rows = 1 and v_cnt >= 1 and v_ok,
        'detail', coalesce(v_msg, format('A duyệt: %s dòng, B thấy %s khách', v_rows, v_cnt)));

      -- =====================================================================
      -- 7. A cho B nghỉ → B mất quyền ngay; B xin vào lại được
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
      update public.store_members set status = 'removed'
      where store_id = v_store and user_id = v_b;
      get diagnostics v_rows = row_count;

      perform set_config('request.jwt.claims', json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
      select count(*) into v_cnt from public.customers where store_id = v_store;
      v_ok := false;
      begin
        insert into public.customers (store_id, name) values (v_store, 'Khách của B sau khi nghỉ');
      exception when others then
        v_ok := true;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '7a', 'test', 'A cho B nghỉ (removed)',
        'expected', 'B không thấy dữ liệu, thêm bị chặn',
        'pass', v_rows = 1 and v_cnt = 0 and v_ok,
        'detail', format('A đổi: %s dòng, B thấy %s khách, thêm bị chặn: %s', v_rows, v_cnt, v_ok));

      v_json := public.request_join_store(v_code);
      v_res := v_res || jsonb_build_object(
        'stt', '7b', 'test', 'B (đã nghỉ) xin vào lại bằng mã',
        'expected', 'pending',
        'pass', coalesce(v_json ->> 'status' = 'pending', false),
        'detail', v_json::text);

      -- =====================================================================
      -- 8. Không ai cho nghỉ được chủ quán A
      -- =====================================================================
      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
      v_rows := null; v_msg := null;
      begin
        update public.store_members set status = 'removed'
        where store_id = v_store and user_id = v_a;
        get diagnostics v_rows = row_count;
      exception when others then
        v_rows := -1; v_msg := sqlerrm;
      end;

      perform set_config('request.jwt.claims', json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
      v_cnt := null;
      begin
        update public.store_members set status = 'removed'
        where store_id = v_store and user_id = v_a;
        get diagnostics v_cnt = row_count;
      exception when others then
        v_cnt := -1;
      end;

      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
      select status into v_text from public.store_members where store_id = v_store and user_id = v_a;
      v_res := v_res || jsonb_build_object(
        'stt', '8', 'test', 'A tự cho mình nghỉ; B cho A nghỉ',
        'expected', 'Đều không được, A vẫn approved',
        'pass', coalesce(v_text = 'approved', false),
        'detail', format('A tự đổi: %s dòng, B đổi: %s dòng, trạng thái A: %s %s',
                         v_rows, v_cnt, v_text, coalesce(v_msg, '')));

      -- =====================================================================
      -- 9. Dòng con khác cửa hàng với dòng cha bị chặn
      -- =====================================================================
      v_store2 := public.create_store('Cửa hàng thứ hai của A');
      v_ok := false; v_state := null; v_msg := null;
      begin
        -- Dòng bánh ghi store_id của cửa hàng 2 nhưng gắn vào đơn của cửa hàng 1.
        insert into public.order_items (store_id, order_id, product_id, product_name, unit_price, quantity)
        values (v_store2, v_order, v_product, 'Bánh lạc cửa hàng', 100000, 1);
      exception when others then
        v_ok := true; v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '9', 'test', 'Dòng bánh có store_id khác với đơn',
        'expected', 'Bị chặn (lỗi khóa ngoại 23503)',
        'pass', v_ok and v_state = '23503',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- =====================================================================
      -- 10. Hai đơn trùng mã trong cùng cửa hàng → server tự đổi mã
      -- =====================================================================
      v_ok := true; v_msg := null;
      begin
        insert into public.orders (store_id, code, customer_id)
        values (v_store, 'DH-260101-DUP', v_customer) returning id into v_order2;
        insert into public.orders (store_id, code, customer_id)
        values (v_store, 'DH-260101-DUP', v_customer) returning id into v_order3;
      exception when others then
        v_ok := false; v_msg := sqlerrm;
      end;
      select count(*), count(distinct code), string_agg(code, ', ')
        into v_cnt, v_cnt2, v_text
      from public.orders where id in (v_order2, v_order3);
      v_res := v_res || jsonb_build_object(
        'stt', '10', 'test', 'Hai đơn cùng mã DH-260101-DUP',
        'expected', 'Cả 2 đơn được lưu, 2 mã khác nhau',
        'pass', v_ok and v_cnt = 2 and v_cnt2 = 2,
        'detail', coalesce(v_msg, format('mã sau khi lưu: %s', v_text)));

      -- =====================================================================
      -- 11. Xóa bánh đang có trong đơn bị chặn
      -- =====================================================================
      v_ok := false; v_state := null; v_msg := null;
      begin
        delete from public.products where id = v_product;
      exception when others then
        v_ok := true; v_state := sqlstate; v_msg := sqlerrm;
      end;
      select count(*) into v_cnt from public.products where id = v_product;
      v_res := v_res || jsonb_build_object(
        'stt', '11', 'test', 'Xóa bánh đang có trong đơn',
        'expected', 'Bị chặn (lỗi 23503), bánh vẫn còn',
        'pass', v_ok and v_state = '23503' and v_cnt = 1,
        'detail', coalesce(v_state || ': ' || v_msg, 'Xóa được – SAI'));

      -- =====================================================================
      -- 12. Bán thành phẩm (migration 0005) – vẫn đang là A
      -- =====================================================================
      v_ok := true; v_msg := null;
      begin
        insert into public.ingredients (store_id, name, base_unit, purchase_unit, purchase_factor, kind)
        values (v_store, 'Nếp', 'g', 'kg', 1000, 'raw') returning id into v_raw;
        insert into public.ingredients (store_id, name, base_unit, purchase_unit, purchase_factor, kind)
        values (v_store, 'Lá chuối', 'lá', 'bó', 50, 'packaging') returning id into v_pack;
        -- Bán thành phẩm: không có đơn vị mua, có "1 mẻ ra".
        insert into public.ingredients (store_id, name, base_unit, kind, batch_yield)
        values (v_store, 'Nếp xào', 'g', 'semi', 5000) returning id into v_semi;
        insert into public.ingredients (store_id, name, base_unit, kind, batch_yield)
        values (v_store, 'Nhân đậu', 'g', 'semi', 3000) returning id into v_semi2;
        insert into public.semi_components (store_id, semi_id, component_id, quantity)
        values (v_store, v_semi, v_raw, 5000);
      exception when others then
        v_ok := false; v_msg := sqlstate || ': ' || sqlerrm;
      end;
      select count(*) into v_cnt from public.semi_components where semi_id = v_semi;
      v_res := v_res || jsonb_build_object(
        'stt', '12a', 'test', 'A tạo nguyên liệu, vật tư, bán thành phẩm + công thức mẻ',
        'expected', 'Lưu được, công thức mẻ có 1 dòng',
        'pass', v_ok and v_cnt = 1,
        'detail', coalesce(v_msg, format('số dòng công thức mẻ: %s', v_cnt)));

      -- C (người ngoài) không đọc / ghi được công thức bán thành phẩm.
      perform set_config('request.jwt.claims', json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
      select count(*) into v_cnt from public.semi_components where store_id = v_store;
      v_ok := false; v_state := null;
      begin
        insert into public.semi_components (store_id, semi_id, component_id, quantity)
        values (v_store, v_semi, v_pack, 1);
      exception when others then
        v_ok := true; v_state := sqlstate;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12b', 'test', 'C đọc / thêm công thức bán thành phẩm của cửa hàng A',
        'expected', 'Không thấy dòng nào, thêm bị chặn (42501)',
        'pass', v_cnt = 0 and v_ok and v_state = '42501',
        'detail', format('thấy %s dòng, lỗi khi thêm: %s', v_cnt, v_state));

      perform set_config('request.jwt.claims', json_build_object('sub', v_a, 'role', 'authenticated')::text, true);

      -- Lồng bán thành phẩm trong bán thành phẩm.
      v_state := null;
      begin
        insert into public.semi_components (store_id, semi_id, component_id, quantity)
        values (v_store, v_semi, v_semi2, 100);
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12c', 'test', 'Thêm bán thành phẩm làm thành phần của bán thành phẩm khác',
        'expected', 'Bị chặn (BK002)',
        'pass', v_state = 'BK002',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- Bán thành phẩm tự chứa chính nó.
      v_state := null;
      begin
        insert into public.semi_components (store_id, semi_id, component_id, quantity)
        values (v_store, v_semi, v_semi, 100);
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12d', 'test', 'Bán thành phẩm tự chứa chính nó',
        'expected', 'Bị chặn (BK002 hoặc 23514)',
        'pass', v_state in ('BK002', '23514'),
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- Công thức mẻ cho thứ KHÔNG phải bán thành phẩm.
      v_state := null;
      begin
        insert into public.semi_components (store_id, semi_id, component_id, quantity)
        values (v_store, v_raw, v_pack, 1);
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12e', 'test', 'Gắn công thức mẻ cho nguyên liệu thường',
        'expected', 'Bị chặn (BK001)',
        'pass', v_state = 'BK001',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- Bán thành phẩm trong phiếu đi chợ.
      v_state := null;
      begin
        insert into public.purchases (store_id) values (v_store) returning id into v_purchase;
        insert into public.purchase_items (store_id, purchase_id, ingredient_id, quantity, purchase_factor, total_price)
        values (v_store, v_purchase, v_semi, 1, 1, 10000);
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12f', 'test', 'Đưa bán thành phẩm vào phiếu đi chợ',
        'expected', 'Bị chặn (BK003)',
        'pass', v_state = 'BK003',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- Bán thành phẩm thiếu "1 mẻ ra".
      v_state := null;
      begin
        insert into public.ingredients (store_id, name, base_unit, kind)
        values (v_store, 'Thịt ướp', 'g', 'semi');
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12g', 'test', 'Bán thành phẩm không có "1 mẻ ra bao nhiêu"',
        'expected', 'Bị chặn (23514)',
        'pass', v_state = '23514',
        'detail', coalesce(v_state || ': ' || v_msg, 'Thêm được – SAI'));

      -- Đổi "Nếp" (đang là thành phần của Nếp xào) thành bán thành phẩm.
      v_state := null;
      begin
        update public.ingredients set kind = 'semi', batch_yield = 1000,
          purchase_unit = null, purchase_factor = null
        where id = v_raw;
      exception when others then
        v_state := sqlstate; v_msg := sqlerrm;
      end;
      v_res := v_res || jsonb_build_object(
        'stt', '12h', 'test', 'Đổi thành phần của bán thành phẩm thành bán thành phẩm',
        'expected', 'Bị chặn (BK004)',
        'pass', v_state = 'BK004',
        'detail', coalesce(v_state || ': ' || v_msg, 'Đổi được – SAI'));

      -- Hoàn tác TOÀN BỘ dữ liệu thử.
      raise exception '__RLS_TEST_ROLLBACK__';
    exception when others then
      if sqlerrm <> '__RLS_TEST_ROLLBACK__' then
        v_res := v_res || jsonb_build_object(
          'stt', '!', 'test', 'Lỗi không mong đợi (các test sau đó không chạy)',
          'expected', 'Không có lỗi',
          'pass', false,
          'detail', sqlstate || ': ' || sqlerrm);
      end if;
    end;
  end if;

  -- Về lại quyền postgres để ghi kết quả.
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);

  insert into rls_test_results (stt, test, expected, pass, detail)
  select e ->> 'stt', e ->> 'test', e ->> 'expected', (e ->> 'pass')::boolean, e ->> 'detail'
  from jsonb_array_elements(v_res) with ordinality as t (e, i)
  order by i;
end;
$$;

select
  stt      as "STT",
  test     as "Tên test",
  expected as "Kết quả mong đợi",
  case when pass then 'PASS' else 'FAIL' end as "Kết quả",
  detail   as "Chi tiết"
from rls_test_results
order by no;
