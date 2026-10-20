import 'package:uuid/uuid.dart';

import '../utils/vietnamese_text.dart';
import 'app_database.dart';

// Thao tác chung cho bảng danh mục (khách hàng, bánh, nguyên liệu, topping).
// Ghi vào database trên máy; PowerSync tự gửi lên server (chạy được khi offline).

/// Tạo id mới ngay trên máy (cần cho offline).
String newId() => const Uuid().v4();

/// Ngừng dùng / Dùng lại (cột is_active).
Future<void> setActiveRow(String table, String id, {required bool active}) =>
    appDb.execute('UPDATE $table SET is_active = ? WHERE id = ?', [active ? 1 : 0, id]);

/// Xóa hẳn. Chỉ gọi khi đã chắc dòng này chưa được dùng ở đâu (CLAUDE.md 3.2).
Future<void> deleteById(String table, String id) =>
    appDb.execute('DELETE FROM $table WHERE id = ?', [id]);

/// Dòng danh mục có tên trùng.
class DuplicateName {
  const DuplicateName({required this.id, required this.name, required this.isActive});
  final String id;
  final String name;
  final bool isActive;
}

/// Tìm dòng KHÁC trong cùng cửa hàng có tên trùng theo quy tắc [nameKey]
/// (tính cả dòng đã ngừng dùng). So trong Dart vì lower() của SQLite chỉ xử lý
/// chữ không dấu.
Future<DuplicateName?> findDuplicateName(
  String table, {
  required String storeId,
  required String name,
  String? excludeId,
}) async {
  final key = nameKey(name);
  final rows = await appDb.getAll(
    'SELECT id, name, is_active FROM $table WHERE store_id = ? AND id != ?',
    [storeId, excludeId ?? ''],
  );
  for (final row in rows) {
    if (nameKey(row['name'] as String? ?? '') == key) {
      return DuplicateName(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        isActive: (row['is_active'] as int? ?? 1) != 0,
      );
    }
  }
  return null;
}
