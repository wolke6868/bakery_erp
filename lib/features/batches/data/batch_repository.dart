import 'dart:math';

import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/batch_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/theme/batch_palette.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_date.dart';
import '../../orders/data/order_repository.dart';
import '../../orders/models/order.dart';
import '../models/batch.dart';

/// Đọc / ghi Đợt bánh trên database trên máy (PowerSync, chạy được offline).
/// Gán / bỏ đơn khỏi đợt tính lại cờ "Đơn đặt thêm" (lib/core/calc/batch_calc.dart).
class BatchRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const BatchRepository({this.db, this.random});

  final PowerSyncDatabase? db;

  /// Bộ ngẫu nhiên chọn màu đợt mới – chỉ truyền khi test.
  final Random? random;
  PowerSyncDatabase get _database => db ?? appDb;
  OrderRepository get _orders => OrderRepository(db: db);

  /// Đọc nhiều bảng → khai báo rõ bảng cần theo dõi (CLAUDE.md).
  static const watchedTables = OrderRepository.watchedTables;

  /// Mọi đợt của cửa hàng kèm đơn. Tự cập nhật.
  Stream<List<BatchWithOrders>> watchAll(String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadAll(storeId));

  Future<List<BatchWithOrders>> loadAll(String storeId) async {
    final rows = await _database.getAll('SELECT * FROM batches WHERE store_id = ?', [storeId]);
    final orders = await _orders.loadAll(storeId);
    final byBatch = <String, List<Order>>{};
    for (final o in orders) {
      if (o.batchId != null) byBatch.putIfAbsent(o.batchId!, () => []).add(o);
    }
    final result = [for (final r in rows) BatchWithOrders(Batch.fromRow(r), byBatch[r['id']] ?? const [])];
    // Ngày giao dự kiến gần nhất trước (chưa có ngày xếp sau), rồi theo tên.
    result.sort((a, b) {
      final da = a.batch.expectedDate;
      final db = b.batch.expectedDate;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if ((da == null) != (db == null)) return da == null ? 1 : -1;
      return compareVietnamese(a.batch.name, b.batch.name);
    });
    return result;
  }

  /// Một đợt kèm đơn (null nếu đã bị xóa). Tự cập nhật.
  Stream<BatchWithOrders?> watchOne(String id) => _database.onChange(watchedTables).asyncMap((_) => loadOne(id));

  Future<BatchWithOrders?> loadOne(String id) async {
    final row = await _database.getOptional('SELECT * FROM batches WHERE id = ?', [id]);
    if (row == null) return null;
    final batch = Batch.fromRow(row);
    final orders = await _orders.loadAll(batch.storeId);
    return BatchWithOrders(batch, orders.where((o) => o.batchId == id).toList());
  }

  /// Chỉ thông tin đợt (không kèm đơn). null nếu không còn.
  Future<Batch?> loadBatch(String id) async {
    final row = await _database.getOptional('SELECT * FROM batches WHERE id = ?', [id]);
    return row == null ? null : Batch.fromRow(row);
  }

  /// Đợt còn nhận đơn (chưa Hoàn thành) – cho ô chọn Đợt trong form đơn.
  Future<List<Batch>> loadOpen(String storeId) async {
    final rows = await _database.getAll("SELECT * FROM batches WHERE store_id = ? AND status <> 'completed'", [
      storeId,
    ]);
    return rows.map(Batch.fromRow).toList();
  }

  /// Màn Gom đơn: đợt + đơn chưa gán gom được. Tự cập nhật (ví dụ vừa tạo đơn mới).
  Stream<({Batch? batch, List<Order> orders})> watchAssignable(String batchId) =>
      _database.onChange(watchedTables).asyncMap((_) async {
        final batch = await loadBatch(batchId);
        final orders = batch == null ? const <Order>[] : await loadUnassignedOrders(batch.storeId);
        return (batch: batch, orders: orders);
      });

  /// Đơn chưa gán đợt và gom được (Mới / Chờ giao).
  Future<List<Order>> loadUnassignedOrders(String storeId) async {
    final orders = await _orders.loadAll(storeId);
    return orders.where((o) => o.batchId == null && o.status.assignable).toList();
  }

  /// Đợt KHÁC trùng tên (chỉ để cảnh báo, vẫn cho lưu).
  Future<Batch?> findSameName(String storeId, String name, {String? excludeId}) async {
    final rows = await _database.getAll('SELECT * FROM batches WHERE store_id = ?', [storeId]);
    final key = nameKey(name);
    for (final r in rows) {
      if (r['id'] != excludeId && nameKey(r['name'] as String? ?? '') == key) return Batch.fromRow(r);
    }
    return null;
  }

  /// Màu cho ĐỢT MỚI (người dùng không chọn): ngẫu nhiên trong các màu chưa được dùng bởi
  /// đợt chưa Hoàn thành; hết màu trống thì ngẫu nhiên trong các màu ít dùng nhất.
  Future<int> suggestColor(String storeId) async {
    final open = await loadOpen(storeId);
    return pickBatchColor(open.map((b) => b.effectiveColor), paletteSize: batchPalette.length, random: random);
  }

  /// Tạo đợt; màu tự chọn bằng [suggestColor].
  Future<String> insert({required String storeId, required String name, DateTime? expectedDate, String? note}) async {
    final id = newId();
    final color = await suggestColor(storeId);
    await _database.execute(
      'INSERT INTO batches (id, store_id, name, status, expected_delivery_date, note, color_index) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [id, storeId, cleanName(name), BatchStatus.collecting.code, _date(expectedDate), _nullIfEmpty(note), color],
    );
    return id;
  }

  /// Sửa đợt (tên, ngày giao dự kiến, ghi chú). KHÔNG đụng tới màu – đợt cũ chưa có màu
  /// vẫn hiện màu suy ra từ id.
  Future<void> update(String id, {required String name, DateTime? expectedDate, String? note}) => _database.execute(
    'UPDATE batches SET name = ?, expected_delivery_date = ?, note = ? WHERE id = ?',
    [cleanName(name), _date(expectedDate), _nullIfEmpty(note), id],
  );

  /// Đổi trạng thái đợt (1 transaction). Đi kèm (bước 3.3 / 3.6b):
  /// - lùi Nấu bánh → Lên đơn: mọi đơn của đợt thành đơn chính ([clearsLateFlags]);
  /// - Nấu bánh → Đang giao: mọi đơn MỚI của đợt chuyển Chờ giao ([promotesNewOrders]);
  /// - lùi Đang giao → Nấu bánh: nếu [demoteAwaiting] (mặc định có) thì đơn Chờ giao về Mới
  ///   ([offersDemoteAwaiting]). Đơn Treo / Hủy / Đã giao luôn giữ nguyên.
  /// - completed_at (bước 6.1): vào Hoàn thành → ghi thời điểm ([nowUtc], mặc định bây giờ); trạng thái
  ///   khác → null.
  Future<void> setStatus(String id, BatchStatus status, {bool demoteAwaiting = true, DateTime? nowUtc}) =>
      _database.writeTransaction((tx) async {
        final row = await tx.getOptional('SELECT status FROM batches WHERE id = ?', [id]);
        if (row == null) throw StateError('Đợt này không còn (có thể đã bị xóa ở máy khác).');
        final from = BatchStatus.fromCode(row['status'] as String?);
        final completedAt = status != BatchStatus.completed
            ? null
            : from == BatchStatus.completed
            ? (await tx.get('SELECT completed_at FROM batches WHERE id = ?', [id]))['completed_at']
            : (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
        await tx.execute('UPDATE batches SET status = ?, completed_at = ? WHERE id = ?', [status.code, completedAt, id]);
        if (clearsLateFlags(from, status)) {
          await tx.execute('UPDATE orders SET is_late_addition = 0 WHERE batch_id = ? AND is_late_addition = 1', [id]);
        }
        if (promotesNewOrders(from, status)) {
          await tx.execute("UPDATE orders SET status = 'awaiting_delivery' WHERE batch_id = ? AND status = 'new'", [id]);
        }
        if (offersDemoteAwaiting(from, status) && demoteAwaiting) {
          await tx.execute("UPDATE orders SET status = 'new' WHERE batch_id = ? AND status = 'awaiting_delivery'", [id]);
        }
      });

  /// Đổi tay 1 đơn thành đơn chính / đơn đặt thêm (menu trong chi tiết đợt).
  Future<void> setLateAddition(String orderId, {required bool late}) =>
      _database.execute('UPDATE orders SET is_late_addition = ? WHERE id = ?', [late ? 1 : 0, orderId]);

  /// Xóa đợt – chỉ khi không còn đơn nào (kể cả Treo / Hủy). Còn đơn → [StateError].
  Future<void> delete(String id) => _database.writeTransaction((tx) async {
    final row = await tx.get('SELECT COUNT(*) AS n FROM orders WHERE batch_id = ?', [id]);
    final n = row['n'] as int? ?? 0;
    if (n > 0) throw StateError('Đợt còn $n đơn nên không xóa được. Hãy bỏ đơn khỏi đợt trước.');
    await tx.execute('DELETE FROM batches WHERE id = ?', [id]);
  });

  /// Gom nhiều đơn vào đợt (1 transaction). Bỏ qua đơn không gom được (Treo / Hủy /
  /// Đã giao, hoặc đã ở sẵn đợt này). Trả về số đơn đã gán.
  /// Đợt Đang giao: đơn Mới chuyển Chờ giao ([statusWhenAssigned]).
  /// Đợt Hoàn thành / không còn → [StateError].
  Future<int> assignOrders(String batchId, Iterable<String> orderIds) => _database.writeTransaction((tx) async {
    final batch = await tx.getOptional('SELECT status FROM batches WHERE id = ?', [batchId]);
    if (batch == null) throw StateError('Đợt này không còn (có thể đã bị xóa ở máy khác).');
    final batchStatus = BatchStatus.fromCode(batch['status'] as String?);
    final late = lateAdditionFor(batchStatus);
    var count = 0;
    for (final orderId in orderIds) {
      final o = await tx.getOptional('SELECT status, batch_id FROM orders WHERE id = ?', [orderId]);
      if (o == null || o['batch_id'] == batchId) continue;
      final status = o['status'] as String? ?? '';
      if (!isAssignableOrderStatus(status)) continue;
      await tx.execute('UPDATE orders SET batch_id = ?, is_late_addition = ?, status = ? WHERE id = ?', [
        batchId,
        late ? 1 : 0,
        statusWhenAssigned(status, batchStatus),
        orderId,
      ]);
      count++;
    }
    return count;
  });

  /// Bỏ đơn khỏi đợt: đơn vẫn còn, về "Chưa gán đợt", hết là Đơn đặt thêm;
  /// đơn Chờ giao về Mới ([statusWhenRemoved]).
  Future<void> removeOrder(String orderId) => _database.writeTransaction((tx) async {
    final o = await tx.getOptional('SELECT status FROM orders WHERE id = ?', [orderId]);
    if (o == null) return;
    await tx.execute('UPDATE orders SET batch_id = NULL, is_late_addition = 0, status = ? WHERE id = ?', [
      statusWhenRemoved(o['status'] as String? ?? ''),
      orderId,
    ]);
  });

  static String? _date(DateTime? d) => d == null ? null : dateKey(d);

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
