import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/batch_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/calc_data_repository.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vn_date.dart';
import '../../batches/models/batch.dart';
import '../../orders/data/order_repository.dart';
import '../models/purchase.dart';
import '../models/shopping.dart';

/// Dữ liệu màn đi chợ của 1 phiếu (đọc 1 lần, tự cập nhật).
class ShoppingData {
  const ShoppingData({required this.purchase, required this.batches, required this.list});

  final Purchase purchase;

  /// Các đợt gắn với phiếu (để hiện chip màu).
  final List<Batch> batches;
  final ShoppingList list;
}

/// Phiếu đi chợ (purchases + purchase_items + purchase_batches) – bước 5.1. Ghi qua database trên
/// máy (PowerSync) → chạy offline. Mỗi nguyên liệu 1 dòng / phiếu (mua thêm thì cộng dồn); lưu
/// purchase_factor LÚC MUA. Bán thành phẩm không vào phiếu (server chặn BK003; app không cho chọn).
class PurchaseRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const PurchaseRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Đọc nhiều bảng → khai báo rõ bảng cần theo dõi (CLAUDE.md). Danh sách Cần mua phụ thuộc cả
  /// đơn hàng + công thức.
  static const watchedTables = [
    'purchases',
    'purchase_items',
    'purchase_batches',
    'ingredients',
    'batches',
    ...OrderRepository.watchedTables,
    'products',
    'product_ingredients',
    'topping_ingredients',
    'semi_components',
  ];

  // ---------------------------------------------------------------------------
  // Đọc
  // ---------------------------------------------------------------------------

  /// Mọi phiếu của cửa hàng (mới nhất trước), kèm dòng mua + đợt gắn.
  Future<List<Purchase>> loadAll(String storeId) async {
    final rows = await _database.getAll(
      'SELECT * FROM purchases WHERE store_id = ? ORDER BY purchased_at DESC, created_at DESC',
      [storeId],
    );
    final links = await _database.getAll(
      'SELECT purchase_id, batch_id FROM purchase_batches WHERE store_id = ? ORDER BY batch_id',
      [storeId],
    );
    final items = await _database.getAll(
      'SELECT pi.*, i.name AS ingredient_name, i.kind AS ingredient_kind, i.purchase_unit AS ingredient_purchase_unit '
      'FROM purchase_items pi LEFT JOIN ingredients i ON i.id = pi.ingredient_id WHERE pi.store_id = ? '
      'ORDER BY pi.created_at, pi.id',
      [storeId],
    );
    final batchesOf = <String, List<String>>{};
    for (final l in links) {
      batchesOf.putIfAbsent(l['purchase_id'] as String, () => []).add(l['batch_id'] as String);
    }
    final itemsOf = <String, List<PurchaseItem>>{};
    for (final i in items) {
      itemsOf.putIfAbsent(i['purchase_id'] as String, () => []).add(PurchaseItem.fromRow(i));
    }
    return [
      for (final r in rows)
        Purchase(
          id: r['id'] as String,
          storeId: r['store_id'] as String? ?? '',
          purchasedAt: parseTimestamp(r['purchased_at'] as String?) ?? DateTime.now().toUtc(),
          note: r['note'] as String?,
          batchIds: batchesOf[r['id']] ?? const [],
          items: itemsOf[r['id']] ?? const [],
        ),
    ];
  }

  Future<Map<String, Batch>> _batches(String storeId) async {
    final rows = await _database.getAll('SELECT * FROM batches WHERE store_id = ?', [storeId]);
    return {for (final r in rows) r['id'] as String: Batch.fromRow(r)};
  }

  /// Danh sách phiếu + thông tin các đợt (chip màu). Tự cập nhật.
  /// LƯU Ý: luồng chỉ nghe được 1 lần – nghe trong State hoặc StreamBuilder ở GỐC màn.
  Stream<({List<Purchase> purchases, Map<String, Batch> batches})> watchList(String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) async {
        return (purchases: await loadAll(storeId), batches: await _batches(storeId));
      });

  /// Dữ liệu màn đi chợ của phiếu [purchaseId] (null nếu phiếu đã bị xóa).
  Future<ShoppingData?> loadShopping(String purchaseId) async {
    final row = await _database.getOptional('SELECT store_id FROM purchases WHERE id = ?', [purchaseId]);
    if (row == null) return null;
    final storeId = row['store_id'] as String;
    final purchases = await loadAll(storeId);
    final current = purchases.firstWhere((p) => p.id == purchaseId);
    final needs = BatchNeeds(
      await loadCalcData(storeId, db: _database),
      await OrderRepository(db: db).loadAll(storeId),
    );
    final batches = await _batches(storeId);
    return ShoppingData(
      purchase: current,
      batches: [for (final id in current.batchIds) ?batches[id]],
      list: buildShoppingList(current: current, purchases: purchases, needs: needs),
    );
  }

  Stream<ShoppingData?> watchShopping(String purchaseId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadShopping(purchaseId));

  /// Đi chợ của 1 đợt (chi tiết đợt): phiếu gắn đợt + tiền chia cho đợt + số món còn thiếu.
  Future<BatchShopping> loadBatchShopping(String batchId, String storeId) async {
    final purchases = await loadAll(storeId);
    final needs = BatchNeeds(
      await loadCalcData(storeId, db: _database),
      await OrderRepository(db: db).loadAll(storeId),
    );
    return buildBatchShopping(batchId: batchId, purchases: purchases, needs: needs);
  }

  Stream<BatchShopping> watchBatchShopping(String batchId, String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadBatchShopping(batchId, storeId));

  // ---------------------------------------------------------------------------
  // Ghi (1 transaction mỗi thao tác)
  // ---------------------------------------------------------------------------

  /// Tạo phiếu (ngày = [purchasedAtUtc], mặc định bây giờ) gắn các đợt [batchIds] (≥ 1, chưa
  /// Hoàn thành). Trả về id phiếu.
  Future<String> create({required String storeId, required List<String> batchIds, DateTime? purchasedAtUtc}) {
    if (batchIds.isEmpty) throw StateError('Chọn ít nhất 1 đợt cho phiếu đi chợ.');
    return _database.writeTransaction((tx) async {
      await _checkOpenBatches(tx.getOptional, batchIds);
      final id = newId();
      await tx.execute('INSERT INTO purchases (id, store_id, purchased_at) VALUES (?, ?, ?)', [
        id,
        storeId,
        (purchasedAtUtc ?? DateTime.now()).toUtc().toIso8601String(),
      ]);
      for (final b in batchIds.toSet()) {
        await tx.execute('INSERT INTO purchase_batches (id, store_id, purchase_id, batch_id) VALUES (?, ?, ?, ?)', [
          newId(),
          storeId,
          id,
          b,
        ]);
      }
      return id;
    });
  }

  /// Đổi các đợt gắn với phiếu (≥ 1). Đợt MỚI thêm vào phải chưa Hoàn thành; đợt đã gắn sẵn (kể
  /// cả đã Hoàn thành) giữ được.
  Future<void> setBatches(String purchaseId, List<String> batchIds) {
    if (batchIds.isEmpty) throw StateError('Phiếu phải gắn ít nhất 1 đợt.');
    return _database.writeTransaction((tx) async {
      final p = await tx.getOptional('SELECT store_id FROM purchases WHERE id = ?', [purchaseId]);
      if (p == null) throw StateError('Phiếu này không còn (có thể đã bị xóa ở máy khác).');
      final existing = {
        for (final r in await tx.getAll('SELECT batch_id FROM purchase_batches WHERE purchase_id = ?', [purchaseId]))
          r['batch_id'] as String,
      };
      final wanted = batchIds.toSet();
      await _checkOpenBatches(tx.getOptional, wanted.difference(existing));
      for (final b in existing.difference(wanted)) {
        await tx.execute('DELETE FROM purchase_batches WHERE purchase_id = ? AND batch_id = ?', [purchaseId, b]);
      }
      for (final b in wanted.difference(existing)) {
        await tx.execute('INSERT INTO purchase_batches (id, store_id, purchase_id, batch_id) VALUES (?, ?, ?, ?)', [
          newId(),
          p['store_id'],
          purchaseId,
          b,
        ]);
      }
    });
  }

  Future<void> _checkOpenBatches(
    Future<Map<String, dynamic>?> Function(String sql, [List<Object?> parameters]) getOptional,
    Iterable<String> batchIds,
  ) async {
    for (final b in batchIds) {
      final row = await getOptional('SELECT name, status FROM batches WHERE id = ?', [b]);
      if (row == null) throw StateError('Đợt bánh không còn (có thể đã bị xóa ở máy khác).');
      if (BatchStatus.fromCode(row['status'] as String?) == BatchStatus.completed) {
        throw StateError('Đợt "${row['name']}" đã Hoàn thành – không gắn vào phiếu đi chợ được.');
      }
    }
  }

  /// Đổi ngày / ghi chú phiếu.
  Future<void> updateInfo(String purchaseId, {required DateTime purchasedAtUtc, String? note}) => _database.execute(
    'UPDATE purchases SET purchased_at = ?, note = ? WHERE id = ?',
    [purchasedAtUtc.toUtc().toIso8601String(), (note?.trim().isEmpty ?? true) ? null : note!.trim(), purchaseId],
  );

  /// Ghi nhận mua 1 nguyên liệu trong phiếu (1 transaction). Mỗi nguyên liệu 1 dòng / phiếu:
  /// đã có dòng → [addToExisting] = true: CỘNG THÊM số lượng + tiền (giữ hệ số lúc mua đầu);
  /// false: THAY số cũ (lưu hệ số hiện tại). Chưa có → thêm dòng (lưu hệ số hiện tại).
  /// Số lượng phải > 0, tiền ≥ 0; bán thành phẩm → [StateError].
  Future<void> saveItem({
    required String purchaseId,
    required String ingredientId,
    required double quantity,
    required int totalPrice,
    bool addToExisting = false,
  }) {
    if (quantity <= 0) throw StateError('Nhập số lượng lớn hơn 0.');
    if (totalPrice < 0) throw StateError('Tiền không được âm.');
    return _database.writeTransaction((tx) async {
      final p = await tx.getOptional('SELECT store_id FROM purchases WHERE id = ?', [purchaseId]);
      if (p == null) throw StateError('Phiếu này không còn (có thể đã bị xóa ở máy khác).');
      final ing = await tx.getOptional('SELECT kind, purchase_factor FROM ingredients WHERE id = ?', [ingredientId]);
      if (ing == null) throw StateError('Nguyên liệu không còn.');
      if (ing['kind'] == 'semi') throw StateError('Bán thành phẩm không mua ngoài chợ.');
      final factor = (ing['purchase_factor'] as num?)?.toDouble() ?? 1;
      final old = await tx.getOptional(
        'SELECT id, quantity, total_price FROM purchase_items WHERE purchase_id = ? AND ingredient_id = ?',
        [purchaseId, ingredientId],
      );
      if (old == null) {
        await tx.execute(
          'INSERT INTO purchase_items (id, store_id, purchase_id, ingredient_id, quantity, purchase_factor, total_price) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [newId(), p['store_id'], purchaseId, ingredientId, quantity, factor, totalPrice],
        );
      } else if (addToExisting) {
        await tx.execute('UPDATE purchase_items SET quantity = ?, total_price = ? WHERE id = ?', [
          ((old['quantity'] as num?)?.toDouble() ?? 0) + quantity,
          ((old['total_price'] as num?)?.toInt() ?? 0) + totalPrice,
          old['id'],
        ]);
      } else {
        await tx.execute('UPDATE purchase_items SET quantity = ?, purchase_factor = ?, total_price = ? WHERE id = ?', [
          quantity,
          factor,
          totalPrice,
          old['id'],
        ]);
      }
    });
  }

  Future<void> deleteItem(String itemId) => _database.execute('DELETE FROM purchase_items WHERE id = ?', [itemId]);

  /// Xóa phiếu kèm dòng mua + liên kết đợt (1 transaction).
  Future<void> delete(String purchaseId) => _database.writeTransaction((tx) async {
    await tx.execute('DELETE FROM purchase_items WHERE purchase_id = ?', [purchaseId]);
    await tx.execute('DELETE FROM purchase_batches WHERE purchase_id = ?', [purchaseId]);
    await tx.execute('DELETE FROM purchases WHERE id = ?', [purchaseId]);
  });
}
