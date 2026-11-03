import 'package:powersync/powersync.dart';

/// Schema database trên máy (PowerSync). Khớp với supabase/migrations/0001_init_schema.sql
/// và powersync/sync-streams.yaml. Cột `id` do PowerSync tự thêm.
///
/// Đổi kiểu Postgres → máy:
///   uuid, text, timestamptz, date → text
///   bigint (tiền), integer         → integer
///   boolean                        → integer (1 = đúng, 0 = sai)
///   numeric (số lượng, hệ số)      → real (sync-streams đã CAST AS REAL)

const _ts = [Column.text('created_at'), Column.text('updated_at')];

const appSchema = Schema([
  Table('profiles', [Column.text('display_name'), ..._ts]),
  Table('stores', [
    Column.text('name'),
    Column.text('code'),
    Column.text('created_by'),
    ..._ts,
  ]),
  Table('store_members', [
    Column.text('store_id'),
    Column.text('user_id'),
    Column.text('display_name'),
    Column.text('store_name'),
    Column.text('role'),
    Column.text('status'),
    ..._ts,
  ]),
  Table('customers', [
    Column.text('store_id'),
    Column.text('name'),
    Column.text('phone'),
    Column.text('address'),
    Column.text('note'),
    Column.integer('is_active'),
    ..._ts,
  ]),
  Table('ingredients', [
    Column.text('store_id'),
    Column.text('name'),
    Column.text('base_unit'),
    Column.text('purchase_unit'),
    Column.real('purchase_factor'),
    Column.integer('is_active'),
    Column.text('kind'), // raw (Nguyên liệu) / packaging (Vật tư) / semi (Bán thành phẩm)
    Column.real('batch_yield'), // bán thành phẩm: 1 mẻ ra bao nhiêu (đơn vị gốc)
    Column.integer('is_pinned'), // 1 = Nguyên liệu chính: đứng đầu, in đậm trong bảng tổng (migration 0007)
    ..._ts,
  ]),
  // Công thức 1 MẺ bán thành phẩm (định lượng theo đơn vị gốc của thành phần).
  Table('semi_components', [
    Column.text('store_id'),
    Column.text('semi_id'),
    Column.text('component_id'),
    Column.real('quantity'),
    ..._ts,
  ]),
  Table('products', [
    Column.text('store_id'),
    Column.text('name'),
    Column.integer('price'),
    Column.text('description'),
    Column.integer('is_active'),
    ..._ts,
  ]),
  Table('product_ingredients', [
    Column.text('store_id'),
    Column.text('product_id'),
    Column.text('ingredient_id'),
    Column.real('quantity'),
    ..._ts,
  ]),
  Table('toppings', [
    Column.text('store_id'),
    Column.text('name'),
    Column.integer('price'),
    Column.integer('is_active'),
    ..._ts,
  ]),
  Table('topping_ingredients', [
    Column.text('store_id'),
    Column.text('topping_id'),
    Column.text('ingredient_id'),
    Column.real('quantity'),
    ..._ts,
  ]),
  Table('batches', [
    Column.text('store_id'),
    Column.text('name'),
    Column.text('status'),
    Column.text('expected_delivery_date'),
    Column.integer('color_index'), // màu đợt (bảng màu lib/core/theme/batch_palette.dart, migration 0008)
    Column.text('completed_at'), // thời điểm Hoàn thành (UTC; migration 0011 – báo cáo tháng)
    Column.text('note'),
    ..._ts,
  ]),
  Table('orders', [
    Column.text('store_id'),
    Column.text('code'),
    Column.text('customer_id'),
    Column.text('batch_id'),
    Column.text('status'),
    Column.text('delivery_method'),
    Column.text('delivery_address'),
    Column.text('shipper_name'),
    Column.text('due_date'), // yyyy-MM-dd
    Column.text('due_time'), // HH:mm giờ Việt Nam (migration 0006)
    Column.text('delivered_at'), // thời điểm giao, UTC (migration 0010)
    Column.text('status_note'), // lý do Treo / Hủy (migration 0010)
    Column.text('note'),
    Column.integer('is_late_addition'),
    Column.text('created_by'),
    Column.text('created_by_name'),
    ..._ts,
  ]),
  Table('order_items', [
    Column.text('store_id'),
    Column.text('order_id'),
    Column.text('product_id'),
    Column.text('product_name'),
    Column.integer('unit_price'),
    Column.integer('quantity'),
    Column.text('note'),
    ..._ts,
  ]),
  Table('order_item_toppings', [
    Column.text('store_id'),
    Column.text('order_item_id'),
    Column.text('topping_id'),
    Column.text('topping_name'),
    Column.integer('unit_price'),
    Column.integer('quantity'),
    ..._ts,
  ]),
  Table('payments', [
    Column.text('store_id'),
    Column.text('order_id'),
    Column.integer('amount'),
    Column.text('paid_at'),
    Column.text('method'),
    Column.text('note'),
    Column.text('created_by'), // người thu (migration 0009)
    Column.text('created_by_name'),
    ..._ts,
  ]),
  Table('cooking_rounds', [
    Column.text('store_id'),
    Column.text('batch_id'),
    Column.integer('round_no'),
    Column.text('cooked_at'),
    Column.text('note'),
    ..._ts,
  ]),
  Table('cooking_round_items', [
    Column.text('store_id'),
    Column.text('cooking_round_id'),
    Column.text('product_id'),
    Column.integer('quantity'),
    ..._ts,
  ]),
  Table('purchases', [
    Column.text('store_id'),
    Column.text('purchased_at'),
    Column.text('note'),
    ..._ts,
  ]),
  Table('purchase_items', [
    Column.text('store_id'),
    Column.text('purchase_id'),
    Column.text('ingredient_id'),
    Column.real('quantity'),
    Column.real('purchase_factor'),
    Column.integer('total_price'),
    ..._ts,
  ]),
  Table('purchase_batches', [
    Column.text('store_id'),
    Column.text('purchase_id'),
    Column.text('batch_id'),
    ..._ts,
  ]),
  Table('batch_expenses', [
    Column.text('store_id'),
    Column.text('batch_id'),
    Column.text('name'),
    Column.integer('amount'),
    ..._ts,
  ]),

  // ---------------------------------------------------------------------------
  // Bảng CHỈ LƯU TRÊN MÁY (không đồng bộ, không gửi lên server).
  // ---------------------------------------------------------------------------

  /// Thay đổi bị server từ chối khi đồng bộ (CLAUDE.md 3.2).
  Table.localOnly('sync_rejections', [
    Column.integer('crud_id'), // số thứ tự thao tác trong hàng đợi, để không ghi trùng
    Column.text('table_name'),
    Column.text('op'), // PUT (thêm) / PATCH (sửa) / DELETE (xóa)
    Column.text('row_id'),
    Column.text('op_data'), // dữ liệu đã gửi (JSON)
    Column.text('error_code'),
    Column.text('error_message'),
    Column.text('created_at'),
  ]),

  /// Thông tin riêng của máy: dữ liệu trên máy đang thuộc người dùng nào.
  Table.localOnly('local_kv', [Column.text('value')]),
]);

/// Cột kiểu boolean trên server (trên máy lưu 0/1). Gửi lên cần đổi lại true/false.
const booleanColumns = {'is_active', 'is_late_addition'};
