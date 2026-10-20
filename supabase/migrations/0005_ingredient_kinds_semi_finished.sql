-- =============================================================================
-- bakery_erp – 0005_ingredient_kinds_semi_finished.sql
-- Loại nguyên liệu + Bán thành phẩm (đặc thù bánh tét).
--
-- QUYẾT ĐỊNH ĐÃ CHỐT:
--   - ingredients.kind: raw (Nguyên liệu) / packaging (Vật tư) / semi (Bán thành phẩm).
--   - Bán thành phẩm KHÔNG mua ngoài chợ: purchase_unit / purchase_factor được để trống;
--     bắt buộc batch_yield > 0 (1 mẻ ra bao nhiêu, theo đơn vị gốc của nó).
--   - Công thức bán thành phẩm (semi_components) nhập THEO MẺ, chỉ 1 cấp:
--     thành phần chỉ là Nguyên liệu hoặc Vật tư, không phải bán thành phẩm, không phải chính nó.
--   - Phiếu đi chợ không được có bán thành phẩm.
--
-- Mã lỗi riêng do trigger báo (app giải thích bằng tiếng Việt, xem
-- lib/core/data/sync_rejection_messages.dart):
--   BK001  semi_id không phải bán thành phẩm
--   BK002  thành phần là bán thành phẩm (không cho lồng)
--   BK003  phiếu đi chợ có bán thành phẩm
--   BK004  đổi loại nguyên liệu khi đang được dùng ở chỗ không hợp lệ
--
-- THỨ TỰ: chạy file này TRƯỚC, rồi mới triển khai powersync/sync-streams.yaml mới,
-- rồi mới dùng bản app mới.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. ingredients: thêm kind, batch_yield; cho phép trống đơn vị mua khi là bán thành phẩm
-- -----------------------------------------------------------------------------
alter table public.ingredients
  add column kind text not null default 'raw'
    check (kind in ('raw', 'packaging', 'semi')),
  add column batch_yield numeric(12,3) check (batch_yield > 0);

alter table public.ingredients alter column purchase_unit drop not null;
alter table public.ingredients alter column purchase_factor drop not null;

-- Bán thành phẩm: bắt buộc có "1 mẻ ra bao nhiêu".
-- Nguyên liệu / Vật tư: bắt buộc có đơn vị mua + hệ số, không có batch_yield.
alter table public.ingredients add constraint ingredients_kind_fields_check check (
  (kind = 'semi' and batch_yield is not null)
  or (kind <> 'semi' and purchase_unit is not null and purchase_factor is not null and batch_yield is null)
);

-- -----------------------------------------------------------------------------
-- 2. semi_components – công thức 1 MẺ bán thành phẩm (theo đơn vị gốc của thành phần)
-- -----------------------------------------------------------------------------
create table public.semi_components (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores (id),
  semi_id      uuid not null,
  component_id uuid not null,
  quantity     numeric(12,3) not null check (quantity > 0),  -- cho 1 mẻ
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (semi_id, component_id),
  check (semi_id <> component_id),                            -- không tự chứa chính nó
  foreign key (semi_id, store_id) references public.ingredients (id, store_id) on delete cascade,
  foreign key (component_id, store_id) references public.ingredients (id, store_id)
);
create index semi_components_store_id_idx on public.semi_components (store_id);
create index semi_components_component_id_idx on public.semi_components (component_id);

create trigger set_updated_at before update on public.semi_components
  for each row execute function private.set_updated_at();

alter table public.semi_components enable row level security;
create policy members_all on public.semi_components for all to authenticated
  using (private.is_approved_member(store_id)) with check (private.is_approved_member(store_id));

-- -----------------------------------------------------------------------------
-- 3. Trigger kiểm tra
-- -----------------------------------------------------------------------------

-- semi_components: semi_id phải là bán thành phẩm; thành phần không được là bán thành phẩm.
create or replace function private.semi_components_check()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_semi_kind text;
  v_component_kind text;
begin
  select kind into v_semi_kind from public.ingredients where id = new.semi_id;
  if v_semi_kind is distinct from 'semi' then
    raise exception 'Chỉ bán thành phẩm mới có công thức theo mẻ' using errcode = 'BK001';
  end if;
  select kind into v_component_kind from public.ingredients where id = new.component_id;
  if v_component_kind = 'semi' then
    raise exception 'Thành phần của bán thành phẩm không được là bán thành phẩm khác' using errcode = 'BK002';
  end if;
  return new;
end;
$$;

create trigger semi_components_check
  before insert or update on public.semi_components
  for each row execute function private.semi_components_check();

-- purchase_items: không mua bán thành phẩm ngoài chợ.
create or replace function private.purchase_items_check()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (select 1 from public.ingredients where id = new.ingredient_id and kind = 'semi') then
    raise exception 'Bán thành phẩm không mua ngoài chợ, không đưa vào phiếu đi chợ' using errcode = 'BK003';
  end if;
  return new;
end;
$$;

create trigger purchase_items_check
  before insert or update on public.purchase_items
  for each row execute function private.purchase_items_check();

-- ingredients: đổi loại mà làm sai dữ liệu đang có thì chặn.
--   - Thành bán thành phẩm: không được đang là thành phần của bán thành phẩm khác,
--     không được có trong phiếu đi chợ.
--   - Từ bán thành phẩm sang loại khác: không được còn công thức mẻ.
create or replace function private.ingredients_kind_change_check()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.kind is not distinct from old.kind then
    return new;
  end if;
  if new.kind = 'semi' then
    if exists (select 1 from public.semi_components where component_id = new.id) then
      raise exception 'Đang là thành phần của bán thành phẩm khác nên không đổi thành bán thành phẩm được'
        using errcode = 'BK004';
    end if;
    if exists (select 1 from public.purchase_items where ingredient_id = new.id) then
      raise exception 'Đã có trong phiếu đi chợ nên không đổi thành bán thành phẩm được'
        using errcode = 'BK004';
    end if;
  elsif old.kind = 'semi' then
    if exists (select 1 from public.semi_components where semi_id = new.id) then
      raise exception 'Bán thành phẩm còn công thức mẻ nên không đổi loại được'
        using errcode = 'BK004';
    end if;
  end if;
  return new;
end;
$$;

create trigger ingredients_kind_change_check
  before update of kind on public.ingredients
  for each row execute function private.ingredients_kind_change_check();

commit;
