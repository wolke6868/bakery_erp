import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../models/customer.dart';

/// Đọc / ghi khách hàng trên database trên máy (PowerSync tự đồng bộ, chạy được offline).
/// Các danh sách tự cập nhật khi dữ liệu đổi (kể cả do máy khác sửa).
class CustomerRepository {
  const CustomerRepository();

  static const _table = 'customers';

  /// Tất cả khách của cửa hàng (lọc / tìm / sắp xếp làm ở giao diện).
  Stream<List<Customer>> watchAll(String storeId) => appDb
      .watch(
        'SELECT id, name, phone, address, note, is_active FROM customers WHERE store_id = ?',
        parameters: [storeId],
      )
      .map((rows) => rows.map(Customer.fromRow).toList());

  /// Một khách (null nếu đã bị xóa).
  Stream<Customer?> watchOne(String id) => appDb
      .watch('SELECT * FROM customers WHERE id = ?', parameters: [id])
      .map((rows) => rows.isEmpty ? null : Customer.fromRow(rows.first));

  /// Số đơn hàng của khách (có đơn thì không cho xóa).
  Stream<int> watchOrderCount(String customerId) => appDb
      .watch('SELECT count(*) AS n FROM orders WHERE customer_id = ?', parameters: [customerId])
      .map((rows) => rows.first['n'] as int? ?? 0);

  /// Khách KHÁC trong cùng cửa hàng có cùng số điện thoại.
  Future<List<Customer>> findSamePhone(String storeId, String phone, {String? excludeId}) async {
    if (phone.isEmpty) return const [];
    final rows = await appDb.getAll(
      'SELECT * FROM customers WHERE store_id = ? AND phone = ? AND id != ?',
      [storeId, phone, excludeId ?? ''],
    );
    return rows.map(Customer.fromRow).toList();
  }

  /// Khách KHÁC trong cùng cửa hàng có tên trùng (tính cả khách đã ngừng dùng).
  Future<DuplicateName?> findSameName(String storeId, String name, {String? excludeId}) =>
      findDuplicateName(_table, storeId: storeId, name: name, excludeId: excludeId);

  /// Thêm khách mới, trả về id.
  Future<String> insert({
    required String storeId,
    required String name,
    String? phone,
    String? address,
    String? note,
  }) async {
    final id = newId();
    await appDb.execute(
      'INSERT INTO customers (id, store_id, name, phone, address, note, is_active) '
      'VALUES (?, ?, ?, ?, ?, ?, 1)',
      [id, storeId, name, _nullIfEmpty(phone), _nullIfEmpty(address), _nullIfEmpty(note)],
    );
    return id;
  }

  /// Sửa thông tin (chỉ những cột thay đổi được gửi lên server).
  Future<void> update(
    String id, {
    required String name,
    String? phone,
    String? address,
    String? note,
  }) =>
      appDb.execute(
        'UPDATE customers SET name = ?, phone = ?, address = ?, note = ? WHERE id = ?',
        [name, _nullIfEmpty(phone), _nullIfEmpty(address), _nullIfEmpty(note), id],
      );

  Future<void> setActive(String id, {required bool active}) =>
      setActiveRow(_table, id, active: active);

  Future<void> delete(String id) => deleteById(_table, id);

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
