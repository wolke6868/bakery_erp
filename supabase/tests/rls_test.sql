-- =============================================================================
-- bakery_erp – supabase/tests/rls_test.sql
-- Kiểm tra bảo mật (RLS) của 0001_init_schema.sql.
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
