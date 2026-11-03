import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/order_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../models/order.dart';
import '../models/payment.dart';

/// Đọc / ghi các lần thanh toán trên database trên máy (PowerSync, chạy được offline).
/// Quy tắc (CLAUDE.md 4.4): không ghi tiền vượt số còn lại; không ghi tiền MỚI vào đơn Đã hủy
/// (sửa / xóa lần trả cũ vẫn được – để xử lý hoàn tiền ngoài app). Mỗi lần trả lưu người thu.
class PaymentRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const PaymentRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Các lần trả của 1 đơn, mới nhất trước. Tự cập nhật.
  Stream<List<Payment>> watchByOrder(String orderId) =>
      _database.onChange(const ['payments']).asyncMap((_) => loadByOrder(orderId));

  Future<List<Payment>> loadByOrder(String orderId) async {
    final rows = await _database.getAll(
      'SELECT * FROM payments WHERE order_id = ? ORDER BY paid_at DESC, created_at DESC',
      [orderId],
    );
    return rows.map(Payment.fromRow).toList();
  }

  /// Ghi nhận (thêm mới khi [paymentId] = null) hoặc sửa 1 lần trả, trong 1 transaction.
  /// Ném [StateError] nếu: đơn không còn, đơn Đã hủy (khi thêm mới), số tiền ≤ 0 hoặc vượt
  /// số còn lại (khi sửa: số còn lại + chính số tiền đang sửa).
  Future<String> save({
    String? paymentId,
    required String orderId,
    required int amount,
    required PaymentMethod method,
    required DateTime paidAtUtc,
    String? note,
    required String userId,
    required String userName,
  }) => _database.writeTransaction((tx) async {
    final order = await tx.getOptional('SELECT store_id, status FROM orders WHERE id = ?', [orderId]);
    if (order == null) throw StateError('Đơn này không còn (có thể đã bị xóa ở máy khác).');
    final isNew = paymentId == null;
    if (isNew && order['status'] == OrderStatus.cancelled.code) {
      throw StateError('Đơn đã Hủy – không ghi thêm tiền. Hoàn tiền xử lý ngoài app.');
    }

    final total = await _orderTotal(tx.getAll, orderId);
    final others = await tx.get(
      'SELECT COALESCE(SUM(amount), 0) AS paid FROM payments WHERE order_id = ? AND id <> ?',
      [orderId, paymentId ?? ''],
    );
    final max = maxPayment(total: total, paid: (others['paid'] as num?)?.toInt() ?? 0);
    final error = validatePaymentAmount(amount, max);
    if (error != null) throw StateError(error);

    final cleanNote = note?.trim().isEmpty ?? true ? null : note!.trim();
    final paidAt = paidAtUtc.toUtc().toIso8601String();
    if (isNew) {
      final id = newId();
      await tx.execute(
        'INSERT INTO payments (id, store_id, order_id, amount, paid_at, method, note, created_by, created_by_name) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, order['store_id'], orderId, amount, paidAt, method.code, cleanNote, userId, userName],
      );
      return id;
    }
    // Sửa: KHÔNG đổi người thu ban đầu.
    await tx.execute('UPDATE payments SET amount = ?, paid_at = ?, method = ?, note = ? WHERE id = ?', [
      amount,
      paidAt,
      method.code,
      cleanNote,
      paymentId,
    ]);
    return paymentId;
  });

  /// "Thu đủ tất cả" (thẻ giao nhiều đơn, bước 3.6d): tạo 1 lần trả cho MỖI đơn còn nợ, đúng số
  /// còn lại, trong 1 transaction. Bỏ qua đơn Hủy / Treo (không tính vào tổng) và đơn đã đủ.
  /// Trả về số lần trả đã tạo.
  Future<int> payAllRemaining(
    Iterable<String> orderIds, {
    required PaymentMethod method,
    required DateTime paidAtUtc,
    required String userId,
    required String userName,
  }) => _database.writeTransaction((tx) async {
    var count = 0;
    for (final orderId in orderIds) {
      final order = await tx.getOptional('SELECT store_id, status FROM orders WHERE id = ?', [orderId]);
      if (order == null) continue;
      final status = order['status'] as String? ?? '';
      if (status == OrderStatus.cancelled.code || status == OrderStatus.onHold.code) continue;
      final total = await _orderTotal(tx.getAll, orderId);
      final paidRow = await tx.get('SELECT COALESCE(SUM(amount), 0) AS paid FROM payments WHERE order_id = ?', [
        orderId,
      ]);
      final remaining = total - ((paidRow['paid'] as num?)?.toInt() ?? 0);
      if (remaining <= 0) continue;
      await tx.execute(
        'INSERT INTO payments (id, store_id, order_id, amount, paid_at, method, note, created_by, created_by_name) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          newId(),
          order['store_id'],
          orderId,
          remaining,
          paidAtUtc.toUtc().toIso8601String(),
          method.code,
          'Thu đủ khi giao',
          userId,
          userName,
        ],
      );
      count++;
    }
    return count;
  });

  Future<void> delete(String paymentId) => _database.execute('DELETE FROM payments WHERE id = ?', [paymentId]);

  /// Tổng đơn tính lại từ dòng bánh + topping (bộ tính order_calc).
  static Future<int> _orderTotal(
    Future<List<Map<String, dynamic>>> Function(String sql, [List<Object?> parameters]) getAll,
    String orderId,
  ) async {
    final items = await getAll('SELECT id, unit_price, quantity FROM order_items WHERE order_id = ?', [orderId]);
    final toppings = await getAll(
      'SELECT t.order_item_id, t.unit_price, t.quantity FROM order_item_toppings t '
      'JOIN order_items oi ON oi.id = t.order_item_id WHERE oi.order_id = ?',
      [orderId],
    );
    return orderTotal([
      for (final i in items)
        OrderLineCharge(
          quantity: (i['quantity'] as num?)?.toInt() ?? 0,
          unitPrice: (i['unit_price'] as num?)?.toInt() ?? 0,
          toppings: [
            for (final t in toppings)
              if (t['order_item_id'] == i['id'])
                ToppingCharge((t['unit_price'] as num?)?.toInt() ?? 0, (t['quantity'] as num?)?.toInt() ?? 0),
          ],
        ),
    ]);
  }
}
