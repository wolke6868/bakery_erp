import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/expense_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';

/// 1 chi phí khác của đợt (batch_expenses).
class BatchExpense {
  const BatchExpense({required this.id, required this.batchId, required this.name, required this.amount});

  factory BatchExpense.fromRow(Map<String, dynamic> r) => BatchExpense(
    id: r['id'] as String,
    batchId: r['batch_id'] as String? ?? '',
    name: r['name'] as String? ?? '',
    amount: (r['amount'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String batchId;
  final String name;
  final int amount;
}

/// Chi phí khác của đợt (bước 5.2) – bảng batch_expenses có sẵn. Ghi qua database trên máy
/// (PowerSync) → chạy offline. Số tiền > 0 (app chặn; server cho ≥ 0).
class ExpenseRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const ExpenseRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Chi phí của đợt (cũ trước). Tự cập nhật. LƯU Ý: luồng chỉ nghe được 1 lần – nghe trong State.
  Stream<List<BatchExpense>> watchByBatch(String batchId) =>
      _database.onChange(const ['batch_expenses']).asyncMap((_) => loadByBatch(batchId));

  Future<List<BatchExpense>> loadByBatch(String batchId) async {
    final rows = await _database.getAll('SELECT * FROM batch_expenses WHERE batch_id = ? ORDER BY created_at, id', [
      batchId,
    ]);
    return rows.map(BatchExpense.fromRow).toList();
  }

  /// Tên chọn nhanh: mặc định + tên cửa hàng đã từng dùng (bỏ trùng không phân biệt hoa thường).
  Future<List<String>> quickNames(String storeId) async {
    final rows = await _database.getAll('SELECT DISTINCT name FROM batch_expenses WHERE store_id = ?', [storeId]);
    return mergeExpenseNames(rows.map((r) => r['name'] as String? ?? ''));
  }

  static void _check(String name, int amount) {
    if (cleanName(name).isEmpty) throw StateError('Nhập tên chi phí.');
    if (amount <= 0) throw StateError('Nhập số tiền lớn hơn 0.');
  }

  Future<String> insert({
    required String storeId,
    required String batchId,
    required String name,
    required int amount,
  }) async {
    _check(name, amount);
    final id = newId();
    await _database.execute(
      'INSERT INTO batch_expenses (id, store_id, batch_id, name, amount) VALUES (?, ?, ?, ?, ?)',
      [id, storeId, batchId, cleanName(name), amount],
    );
    return id;
  }

  Future<void> update(String id, {required String name, required int amount}) {
    _check(name, amount);
    return _database.execute('UPDATE batch_expenses SET name = ?, amount = ? WHERE id = ?', [
      cleanName(name),
      amount,
      id,
    ]);
  }

  Future<void> delete(String id) => _database.execute('DELETE FROM batch_expenses WHERE id = ?', [id]);

  /// "Chia cho nhiều đợt": 1 dòng cho MỖI đợt trong [shares] (batchId → tiền), tên
  /// "Gas (chia N đợt)", trong 1 transaction. Phần 0 đ vẫn bỏ qua (server cho ≥ 0 nhưng vô nghĩa).
  Future<void> insertSplit({required String storeId, required String name, required Map<String, int> shares}) {
    final total = shares.values.fold(0, (a, b) => a + b);
    _check(name, total);
    final label = splitExpenseName(name, shares.length);
    return _database.writeTransaction((tx) async {
      for (final e in shares.entries) {
        if (e.value <= 0) continue;
        await tx.execute('INSERT INTO batch_expenses (id, store_id, batch_id, name, amount) VALUES (?, ?, ?, ?, ?)', [
          newId(),
          storeId,
          e.key,
          label,
          e.value,
        ]);
      }
    });
  }
}
