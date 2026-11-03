import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/cooking_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vn_date.dart';
import '../models/cooking_round.dart';

/// Lượt nấu của đợt (cooking_rounds + cooking_round_items) – bước 4.1. Ghi số đã nấu là TÙY CHỌN,
/// chỉ để ước chừng tiến độ. Dòng 0 cái không lưu (database chỉ nhận quantity > 0).
class CookingRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const CookingRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Đọc nhiều bảng → khai báo rõ bảng cần theo dõi (CLAUDE.md).
  static const watchedTables = ['cooking_rounds', 'cooking_round_items', 'products'];

  /// Các lượt nấu của đợt, mới nhất trước. Tự cập nhật.
  /// LƯU Ý: luồng chỉ nghe được 1 lần – nghe trong State (StreamSubscription), không đặt giữa danh sách.
  Stream<List<CookingRound>> watchByBatch(String batchId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadByBatch(batchId));

  Future<List<CookingRound>> loadByBatch(String batchId) async {
    final rounds = await _database.getAll(
      'SELECT * FROM cooking_rounds WHERE batch_id = ? ORDER BY round_no DESC, cooked_at DESC',
      [batchId],
    );
    final items = await _database.getAll(
      'SELECT i.*, p.name AS product_name FROM cooking_round_items i '
      'JOIN cooking_rounds r ON r.id = i.cooking_round_id '
      'LEFT JOIN products p ON p.id = i.product_id WHERE r.batch_id = ?',
      [batchId],
    );
    final byRound = <String, List<CookingRoundItem>>{};
    for (final i in items) {
      byRound
          .putIfAbsent(i['cooking_round_id'] as String, () => [])
          .add(
            CookingRoundItem(
              id: i['id'] as String,
              productId: i['product_id'] as String? ?? '',
              productName: i['product_name'] as String? ?? '(bánh không còn)',
              quantity: (i['quantity'] as num?)?.toInt() ?? 0,
            ),
          );
    }
    return [
      for (final r in rounds)
        CookingRound(
          id: r['id'] as String,
          roundNo: (r['round_no'] as num?)?.toInt() ?? 0,
          cookedAt: parseTimestamp(r['cooked_at'] as String?) ?? DateTime.now().toUtc(),
          note: r['note'] as String?,
          items: byRound[r['id']] ?? const [],
        ),
    ];
  }

  /// Ghi 1 lượt nấu (thêm mới khi [roundId] = null – round_no tự tăng; hoặc sửa: thay toàn bộ
  /// dòng) trong 1 transaction. [quantities]: productId → số cái (≤ 0 bỏ qua).
  /// Không có ô nào > 0 → [StateError].
  Future<String> save({
    String? roundId,
    required String batchId,
    required String storeId,
    required DateTime cookedAtUtc,
    String? note,
    required Map<String, int> quantities,
  }) {
    final error = validateCookedQuantities(quantities);
    if (error != null) throw StateError(error);
    final cleanNote = note?.trim().isEmpty ?? true ? null : note!.trim();
    final cookedAt = cookedAtUtc.toUtc().toIso8601String();
    return _database.writeTransaction((tx) async {
      final String id;
      if (roundId == null) {
        final rows = await tx.getAll('SELECT round_no FROM cooking_rounds WHERE batch_id = ?', [batchId]);
        id = newId();
        await tx.execute(
          'INSERT INTO cooking_rounds (id, store_id, batch_id, round_no, cooked_at, note) VALUES (?, ?, ?, ?, ?, ?)',
          [
            id,
            storeId,
            batchId,
            nextRoundNo(rows.map((r) => (r['round_no'] as num?)?.toInt() ?? 0)),
            cookedAt,
            cleanNote,
          ],
        );
      } else {
        id = roundId;
        final existing = await tx.getOptional('SELECT id FROM cooking_rounds WHERE id = ?', [id]);
        if (existing == null) throw StateError('Lượt nấu này không còn (có thể đã bị xóa ở máy khác).');
        await tx.execute('UPDATE cooking_rounds SET cooked_at = ?, note = ? WHERE id = ?', [cookedAt, cleanNote, id]);
        await tx.execute('DELETE FROM cooking_round_items WHERE cooking_round_id = ?', [id]);
      }
      for (final e in quantities.entries) {
        if (e.value <= 0) continue;
        await tx.execute(
          'INSERT INTO cooking_round_items (id, store_id, cooking_round_id, product_id, quantity) VALUES (?, ?, ?, ?, ?)',
          [newId(), storeId, id, e.key, e.value],
        );
      }
      return id;
    });
  }

  /// Xóa lượt nấu kèm các dòng (1 transaction).
  Future<void> delete(String roundId) => _database.writeTransaction((tx) async {
    await tx.execute('DELETE FROM cooking_round_items WHERE cooking_round_id = ?', [roundId]);
    await tx.execute('DELETE FROM cooking_rounds WHERE id = ?', [roundId]);
  });
}
