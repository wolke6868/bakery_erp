-- =============================================================================
-- bakery_erp – 0001_init_schema.sql
-- Database chính: cửa hàng, thành viên, danh mục, đơn hàng, đợt bánh, đi chợ.
--
-- Quy ước (xem docs/database.md):
--   * Mọi bảng: id uuid (khóa chính duy nhất, app tự tạo được khi offline),
--     created_at, updated_at (trigger tự cập nhật).
--   * Mọi bảng nghiệp vụ có store_id. Bảng con tham chiếu cha bằng khóa ngoại
--     ghép (parent_id, store_id) để dòng con luôn cùng cửa hàng với dòng cha.
--   * Trạng thái: text + CHECK. Tiền: bigint (VND). Số lượng nguyên liệu: numeric(12,3).
--   * Danh mục không xóa cứng (is_active). Danh mục đang dùng thì không xóa được.
-- =============================================================================

-- Chạy toàn bộ file trong 1 transaction: lỗi ở bất kỳ đâu thì không có gì được tạo.
begin;

create schema if not exists private;
grant usage on schema private to authenticated;

-- -----------------------------------------------------------------------------
-- Hàm tiện ích
-- -----------------------------------------------------------------------------

-- Tự cập nhật updated_at khi sửa dòng.
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Chuỗi ngẫu nhiên gồm chữ hoa + số (bỏ các ký tự dễ nhầm: 0, O, 1, I).
create or replace function private.random_code(p_length integer)
returns text
language sql
volatile
set search_path = ''
as $$
  select string_agg(
    substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::integer, 1),
    ''
  )
  from generate_series(1, p_length);
$$;

-- =============================================================================
-- 1. profiles – hồ sơ người dùng (id = auth.users.id)
-- =============================================================================
create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- Tự tạo profile khi có người dùng mới đăng ký.
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
      split_part(coalesce(new.email, ''), '@', 1)
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Tạo profile cho các tài khoản đã có từ trước.
insert into public.profiles (id, display_name)
select u.id, split_part(coalesce(u.email, ''), '@', 1)
from auth.users u
on conflict (id) do nothing;

-- =============================================================================
-- 2. stores – cửa hàng
-- =============================================================================
create table public.stores (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (length(trim(name)) > 0),
  code       text not null unique check (code ~ '^[A-Z0-9]{6}$'),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- =============================================================================
-- 3. store_members – thành viên cửa hàng
-- =============================================================================
create table public.store_members (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores (id),
  user_id      uuid not null references public.profiles (id) on delete cascade,
  display_name text not null default '',
  store_name   text not null default '',  -- lưu sẵn tên cửa hàng lúc gửi yêu cầu (người chờ duyệt vẫn thấy)
  role         text not null default 'staff' check (role in ('owner', 'staff')),
  -- pending: chờ duyệt | approved: đã duyệt | rejected: bị từ chối | removed: đã cho nghỉ
  status       text not null default 'pending'
                 check (status in ('pending', 'approved', 'rejected', 'removed')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (store_id, user_id)
);
create index store_members_user_id_idx on public.store_members (user_id, status);

-- Chỉ cho các bước đổi trạng thái hợp lệ:
--   pending → approved / rejected   (chủ quán duyệt hoặc từ chối)
--   approved → removed              (chủ quán cho nghỉ)
--   rejected / removed → pending    (người dùng nhập mã xin vào lại)
create or replace function private.store_members_check_status()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status is distinct from old.status and not (
       (old.status = 'pending'  and new.status in ('approved', 'rejected'))
    or (old.status = 'approved' and new.status = 'removed')
    or (old.status in ('rejected', 'removed') and new.status = 'pending')
  ) then
    raise exception 'Không thể đổi trạng thái thành viên từ % sang %', old.status, new.status
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger store_members_check_status
  before update on public.store_members
  for each row execute function private.store_members_check_status();

-- Hàm kiểm tra quyền (security definer để không bị vòng lặp RLS).
create or replace function private.is_approved_member(p_store_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.store_members m
    where m.store_id = p_store_id
      and m.user_id = (select auth.uid())
      and m.status = 'approved'
  );
$$;

create or replace function private.is_store_owner(p_store_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.store_members m
    where m.store_id = p_store_id
      and m.user_id = (select auth.uid())
      and m.status = 'approved'
      and m.role = 'owner'
  );
$$;

-- =============================================================================
-- 4. customers – khách hàng
-- =============================================================================
create table public.customers (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores (id),
  name       text not null check (length(trim(name)) > 0),
  phone      text,
  address    text,
  note       text,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, store_id)
);
create index customers_store_id_idx on public.customers (store_id);

-- =============================================================================
-- 5. ingredients – nguyên liệu
-- =============================================================================
create table public.ingredients (
  id              uuid primary key default gen_random_uuid(),
  store_id        uuid not null references public.stores (id),
  name            text not null check (length(trim(name)) > 0),
  base_unit       text not null,                       -- đơn vị dùng trong công thức: g, ml, quả...
  purchase_unit   text not null,                       -- đơn vị khi mua: kg, hộp...
  purchase_factor numeric(12,3) not null default 1 check (purchase_factor > 0), -- 1 đơn vị mua = ? đơn vị gốc
  is_active       boolean not null default true,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (id, store_id)
);
create index ingredients_store_id_idx on public.ingredients (store_id);

-- =============================================================================
-- 6. products – bánh
-- =============================================================================
create table public.products (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores (id),
  name        text not null check (length(trim(name)) > 0),
  price       bigint not null default 0 check (price >= 0),
  description text,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (id, store_id)
);
create index products_store_id_idx on public.products (store_id);

-- =============================================================================
-- 7. product_ingredients – công thức (BOM) cho 1 bánh
-- =============================================================================
create table public.product_ingredients (
  id            uuid primary key default gen_random_uuid(),
  store_id      uuid not null references public.stores (id),
  product_id    uuid not null,
  ingredient_id uuid not null,
  quantity      numeric(12,3) not null check (quantity > 0),  -- theo base_unit, cho 1 bánh
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (product_id, ingredient_id),
  foreign key (product_id, store_id) references public.products (id, store_id) on delete cascade,
  foreign key (ingredient_id, store_id) references public.ingredients (id, store_id)
);
create index product_ingredients_store_id_idx on public.product_ingredients (store_id);
create index product_ingredients_ingredient_id_idx on public.product_ingredients (ingredient_id);

-- =============================================================================
-- 8. toppings + topping_ingredients
-- =============================================================================
create table public.toppings (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores (id),
  name       text not null check (length(trim(name)) > 0),
  price      bigint not null default 0 check (price >= 0),
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, store_id)
);
create index toppings_store_id_idx on public.toppings (store_id);

create table public.topping_ingredients (
  id            uuid primary key default gen_random_uuid(),
  store_id      uuid not null references public.stores (id),
  topping_id    uuid not null,
  ingredient_id uuid not null,
  quantity      numeric(12,3) not null check (quantity > 0),  -- theo base_unit, cho 1 phần topping
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (topping_id, ingredient_id),
  foreign key (topping_id, store_id) references public.toppings (id, store_id) on delete cascade,
  foreign key (ingredient_id, store_id) references public.ingredients (id, store_id)
);
create index topping_ingredients_store_id_idx on public.topping_ingredients (store_id);
create index topping_ingredients_ingredient_id_idx on public.topping_ingredients (ingredient_id);

-- =============================================================================
-- 9. batches – đợt bánh
-- =============================================================================
create table public.batches (
  id                     uuid primary key default gen_random_uuid(),
  store_id               uuid not null references public.stores (id),
  name                   text not null check (length(trim(name)) > 0),
  status                 text not null default 'collecting'
                           check (status in ('collecting', 'cooking', 'delivering', 'completed')),
  expected_delivery_date date,
  note                   text,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  unique (id, store_id)
);
create index batches_store_id_idx on public.batches (store_id);

-- =============================================================================
-- 10. orders – đơn hàng
-- =============================================================================
create table public.orders (
  id               uuid primary key default gen_random_uuid(),
  store_id         uuid not null references public.stores (id),
  code             text not null,                    -- DH-YYMMDD-XXX, tạo trên máy
  customer_id      uuid not null,
  batch_id         uuid,                             -- null = chưa gom vào Đợt
  status           text not null default 'new'
                     check (status in ('new', 'awaiting_delivery', 'delivered', 'on_hold', 'cancelled')),
  delivery_method  text not null default 'pickup' check (delivery_method in ('delivery', 'pickup')),
  delivery_address text,                             -- sao từ khách, sửa được
  shipper_name     text,
  due_date         date,                             -- ngày hẹn (không bắt buộc)
  note             text,
  is_late_addition boolean not null default false,   -- đơn đặt thêm
  created_by       uuid references public.profiles (id) on delete set null default auth.uid(),
  created_by_name  text,                             -- lưu sẵn tên để hiển thị offline
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (id, store_id),
  unique (store_id, code),
  foreign key (customer_id, store_id) references public.customers (id, store_id),
  foreign key (batch_id, store_id) references public.batches (id, store_id)
);
create index orders_customer_id_idx on public.orders (customer_id);
create index orders_batch_id_idx on public.orders (batch_id);
create index orders_created_by_idx on public.orders (created_by);

-- Mã đơn được tạo trên máy (offline). Nếu 2 máy lỡ tạo trùng mã trong cùng
-- cửa hàng, server tự đổi 3 ký tự cuối thay vì báo lỗi (tránh mất đơn).
create or replace function private.orders_ensure_unique_code()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_prefix text;
  v_try    integer := 0;
begin
  if new.code is null or trim(new.code) = '' then
    new.code := 'DH-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD') || '-' || private.random_code(3);
  end if;
  v_prefix := regexp_replace(new.code, '-[^-]*$', '');
  while exists (
    select 1 from public.orders o
    where o.store_id = new.store_id and o.code = new.code and o.id <> new.id
  ) loop
    v_try := v_try + 1;
    new.code := v_prefix || '-' || private.random_code(case when v_try < 10 then 3 else 4 end);
  end loop;
  return new;
end;
$$;

create trigger orders_ensure_unique_code
  before insert on public.orders
  for each row execute function private.orders_ensure_unique_code();

-- =============================================================================
-- 11. order_items – dòng bánh trong đơn (lưu ảnh chụp tên + giá)
-- =============================================================================
create table public.order_items (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores (id),
  order_id     uuid not null,
  product_id   uuid not null,
  product_name text not null,                         -- ảnh chụp lúc tạo đơn
  unit_price   bigint not null check (unit_price >= 0), -- ảnh chụp, sửa được cho bánh đặt riêng
  quantity     integer not null check (quantity > 0),
  note         text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (id, store_id),
  foreign key (order_id, store_id) references public.orders (id, store_id) on delete cascade,
  foreign key (product_id, store_id) references public.products (id, store_id)
);
create index order_items_store_id_idx on public.order_items (store_id);
create index order_items_order_id_idx on public.order_items (order_id);
create index order_items_product_id_idx on public.order_items (product_id);

-- =============================================================================
-- 12. order_item_toppings – topping của 1 dòng bánh
-- =============================================================================
create table public.order_item_toppings (
  id            uuid primary key default gen_random_uuid(),
  store_id      uuid not null references public.stores (id),
  order_item_id uuid not null,
  topping_id    uuid not null,
  topping_name  text not null,                          -- ảnh chụp
  unit_price    bigint not null check (unit_price >= 0), -- ảnh chụp
  quantity      integer not null default 1 check (quantity > 0), -- số phần cho MỖI bánh
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  foreign key (order_item_id, store_id) references public.order_items (id, store_id) on delete cascade,
  foreign key (topping_id, store_id) references public.toppings (id, store_id)
);
create index order_item_toppings_store_id_idx on public.order_item_toppings (store_id);
create index order_item_toppings_order_item_id_idx on public.order_item_toppings (order_item_id);
create index order_item_toppings_topping_id_idx on public.order_item_toppings (topping_id);

-- =============================================================================
-- 13. payments – các lần khách trả tiền
-- =============================================================================
create table public.payments (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores (id),
  order_id   uuid not null,
  amount     bigint not null check (amount > 0),
  paid_at    timestamptz not null default now(),
  method     text not null check (method in ('cash', 'transfer')),
  note       text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (order_id, store_id) references public.orders (id, store_id) on delete cascade
);
create index payments_store_id_idx on public.payments (store_id);
create index payments_order_id_idx on public.payments (order_id);

-- =============================================================================
-- 14. cooking_rounds + cooking_round_items – lượt nấu
-- =============================================================================
create table public.cooking_rounds (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores (id),
  batch_id   uuid not null,
  round_no   integer not null check (round_no > 0),  -- không unique: 2 máy offline có thể trùng số
  cooked_at  timestamptz not null default now(),
  note       text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, store_id),
  foreign key (batch_id, store_id) references public.batches (id, store_id) on delete cascade
);
create index cooking_rounds_store_id_idx on public.cooking_rounds (store_id);
create index cooking_rounds_batch_id_idx on public.cooking_rounds (batch_id);

create table public.cooking_round_items (
  id               uuid primary key default gen_random_uuid(),
  store_id         uuid not null references public.stores (id),
  cooking_round_id uuid not null,
  product_id       uuid not null,
  quantity         integer not null check (quantity > 0),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  foreign key (cooking_round_id, store_id) references public.cooking_rounds (id, store_id) on delete cascade,
  foreign key (product_id, store_id) references public.products (id, store_id)
);
create index cooking_round_items_store_id_idx on public.cooking_round_items (store_id);
create index cooking_round_items_cooking_round_id_idx on public.cooking_round_items (cooking_round_id);
create index cooking_round_items_product_id_idx on public.cooking_round_items (product_id);

-- =============================================================================
-- 15. purchases (phiếu đi chợ) + purchase_items + purchase_batches
-- =============================================================================
create table public.purchases (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores (id),
  purchased_at timestamptz not null default now(),
  note         text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (id, store_id)
);
create index purchases_store_id_idx on public.purchases (store_id);

create table public.purchase_items (
  id              uuid primary key default gen_random_uuid(),
  store_id        uuid not null references public.stores (id),
  purchase_id     uuid not null,
  ingredient_id   uuid not null,
  quantity        numeric(12,3) not null check (quantity > 0),        -- theo đơn vị mua
  purchase_factor numeric(12,3) not null check (purchase_factor > 0), -- lưu lại lúc mua
  total_price     bigint not null check (total_price >= 0),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  foreign key (purchase_id, store_id) references public.purchases (id, store_id) on delete cascade,
  foreign key (ingredient_id, store_id) references public.ingredients (id, store_id)
);
create index purchase_items_store_id_idx on public.purchase_items (store_id);
create index purchase_items_purchase_id_idx on public.purchase_items (purchase_id);
create index purchase_items_ingredient_id_idx on public.purchase_items (ingredient_id);

create table public.purchase_batches (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores (id),
  purchase_id uuid not null,
  batch_id    uuid not null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (purchase_id, batch_id),
  foreign key (purchase_id, store_id) references public.purchases (id, store_id) on delete cascade,
  foreign key (batch_id, store_id) references public.batches (id, store_id) on delete cascade
);
create index purchase_batches_store_id_idx on public.purchase_batches (store_id);
create index purchase_batches_batch_id_idx on public.purchase_batches (batch_id);

-- =============================================================================
-- 16. batch_expenses – chi phí khác của Đợt
-- =============================================================================
create table public.batch_expenses (
  id         uuid primary key default gen_random_uuid(),
  store_id   uuid not null references public.stores (id),
  batch_id   uuid not null,
  name       text not null check (length(trim(name)) > 0),
  amount     bigint not null check (amount >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (batch_id, store_id) references public.batches (id, store_id) on delete cascade
);
create index batch_expenses_store_id_idx on public.batch_expenses (store_id);
create index batch_expenses_batch_id_idx on public.batch_expenses (batch_id);

-- =============================================================================
-- Trigger updated_at cho mọi bảng
-- =============================================================================
create trigger set_updated_at before update on public.profiles            for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.stores              for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.store_members       for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.customers           for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.ingredients         for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.products            for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.product_ingredients for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.toppings            for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.topping_ingredients for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.batches             for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.orders              for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.order_items         for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.order_item_toppings for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.payments            for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.cooking_rounds      for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.cooking_round_items for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.purchases           for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.purchase_items      for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.purchase_batches    for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.batch_expenses      for each row execute function private.set_updated_at();

-- =============================================================================
-- BẢO MẬT (RLS)
-- =============================================================================
alter table public.profiles            enable row level security;
alter table public.stores              enable row level security;
alter table public.store_members       enable row level security;
alter table public.customers           enable row level security;
alter table public.ingredients         enable row level security;
alter table public.products            enable row level security;
alter table public.product_ingredients enable row level security;
alter table public.toppings            enable row level security;
alter table public.topping_ingredients enable row level security;
alter table public.batches             enable row level security;
alter table public.orders              enable row level security;
alter table public.order_items         enable row level security;
alter table public.order_item_toppings enable row level security;
alter table public.payments            enable row level security;
alter table public.cooking_rounds      enable row level security;
alter table public.cooking_round_items enable row level security;
alter table public.purchases           enable row level security;
alter table public.purchase_items      enable row level security;
alter table public.purchase_batches    enable row level security;
alter table public.batch_expenses      enable row level security;

grant execute on function private.is_approved_member(uuid) to authenticated;
grant execute on function private.is_store_owner(uuid) to authenticated;

-- profiles: chỉ đọc/sửa hồ sơ của chính mình (chỉ được sửa display_name).
create policy profiles_select_own on public.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (display_name) on public.profiles to authenticated;

-- stores: thành viên đã duyệt được đọc; chủ quán được đổi tên.
-- Tạo cửa hàng chỉ qua hàm create_store().
create policy stores_select_member on public.stores
  for select to authenticated using (private.is_approved_member(id));
create policy stores_update_owner on public.stores
  for update to authenticated
  using (private.is_store_owner(id)) with check (private.is_store_owner(id));
revoke insert, update, delete on public.stores from anon, authenticated;
grant update (name) on public.stores to authenticated;

-- store_members: đọc dòng của mình + thành viên đã duyệt đọc cả cửa hàng.
-- Chỉ chủ quán được đổi status của nhân viên (duyệt / từ chối / cho nghỉ).
-- Không đổi được dòng chủ quán, nên chủ quán không tự cho nghỉ chính mình.
-- Người bị cho nghỉ (removed) mất quyền ngay vì is_approved_member chỉ nhận 'approved'.
-- Thêm thành viên chỉ qua create_store() / request_join_store().
create policy store_members_select on public.store_members
  for select to authenticated
  using (user_id = (select auth.uid()) or private.is_approved_member(store_id));
create policy store_members_update_owner on public.store_members
  for update to authenticated
  using (private.is_store_owner(store_id) and role <> 'owner')
  with check (private.is_store_owner(store_id) and role <> 'owner');
revoke insert, update, delete on public.store_members from anon, authenticated;
grant update (status) on public.store_members to authenticated;

-- Bảng nghiệp vụ: thành viên đã duyệt được đọc/thêm/sửa/xóa.
create policy members_all on public.customers           for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.ingredients         for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.products            for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.product_ingredients for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.toppings            for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.topping_ingredients for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.batches             for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.orders              for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.order_items         for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.order_item_toppings for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.payments            for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.cooking_rounds      for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.cooking_round_items for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.purchases           for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.purchase_items      for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.purchase_batches    for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));
create policy members_all on public.batch_expenses      for all to authenticated using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));

-- =============================================================================
-- HÀM RPC (gọi từ app, CẦN CÓ MẠNG)
-- =============================================================================

-- Tạo cửa hàng mới; người tạo thành chủ quán đã duyệt. Trả về id cửa hàng.
create or replace function public.create_store(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user     uuid := auth.uid();
  v_store_id uuid;
  v_code     text;
begin
  if v_user is null then
    raise exception 'Chưa đăng nhập';
  end if;
  if coalesce(trim(p_name), '') = '' then
    raise exception 'Tên cửa hàng không được để trống';
  end if;

  loop
    v_code := private.random_code(6);
    exit when not exists (select 1 from public.stores where code = v_code);
  end loop;

  insert into public.stores (name, code, created_by)
  values (trim(p_name), v_code, v_user)
  returning id into v_store_id;

  insert into public.store_members (store_id, user_id, display_name, store_name, role, status)
  values (
    v_store_id,
    v_user,
    coalesce((select display_name from public.profiles where id = v_user), ''),
    trim(p_name),
    'owner',
    'approved'
  );

  return v_store_id;
end;
$$;

-- Nhân viên nhập mã cửa hàng để xin tham gia (status = pending).
-- Trả về { store_id, store_name, status }.
-- Nếu trước đó bị từ chối hoặc đã bị cho nghỉ thì gửi lại yêu cầu (về pending).
create or replace function public.request_join_store(p_code text)
returns json
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user       uuid := auth.uid();
  v_store_id   uuid;
  v_store_name text;
  v_status     text;
begin
  if v_user is null then
    raise exception 'Chưa đăng nhập';
  end if;

  select s.id, s.name into v_store_id, v_store_name
  from public.stores s
  where s.code = upper(trim(p_code));
  if v_store_id is null then
    raise exception 'Không tìm thấy cửa hàng với mã %', p_code;
  end if;

  select m.status into v_status
  from public.store_members m
  where m.store_id = v_store_id and m.user_id = v_user;

  if v_status is null then
    insert into public.store_members (store_id, user_id, display_name, store_name, role, status)
    values (
      v_store_id,
      v_user,
      coalesce((select display_name from public.profiles where id = v_user), ''),
      v_store_name,
      'staff',
      'pending'
    );
    v_status := 'pending';
  elsif v_status in ('rejected', 'removed') then
    update public.store_members
    set status = 'pending', store_name = v_store_name
    where store_id = v_store_id and user_id = v_user;
    v_status := 'pending';
  end if;

  return json_build_object('store_id', v_store_id, 'store_name', v_store_name, 'status', v_status);
end;
$$;

revoke execute on function public.create_store(text) from public, anon;
revoke execute on function public.request_join_store(text) from public, anon;
grant execute on function public.create_store(text) to authenticated;
grant execute on function public.request_join_store(text) to authenticated;

-- =============================================================================
-- PowerSync: KHÔNG cần lệnh publication ở đây.
-- Publication "powersync" của dự án đã được tạo bằng FOR ALL TABLES, nên mọi
-- bảng mới (kể cả các bảng trong file này) tự động được gửi sang PowerSync.
-- =============================================================================

commit;
