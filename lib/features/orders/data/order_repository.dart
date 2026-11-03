import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/order_status_flow.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vn_date.dart';
import '../../batches/models/batch.dart';
import '../models/order.dart';
import '../models/order_draft.dart';
import 'order_code.dart';

/// Đọc / ghi đơn hàng trên database trên máy (PowerSync, chạy được offline).
/// Tiền đơn KHÔNG lưu, luôn tính bằng bộ tính lib/core/calc/order_calc.dart.
class OrderRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const OrderRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Các bảng cần theo dõi (truy vấn nhiều bảng – CLAUDE.md: khai báo rõ).
  static const watchedTables = ['orders', 'order_items', 'order_item_toppings', 'customers', 'batches', 'payments'];

  static const _orderSql =
      'SELECT o.*, c.name AS customer_name, c.phone AS customer_phone, b.name AS batch_name, b.status AS batch_status, b.color_index AS batch_color_index, '
      '(SELECT COALESCE(SUM(p.amount), 0) FROM payments p WHERE p.order_id = o.id) AS paid_amount '
      'FROM orders o LEFT JOIN customers c ON c.id = o.customer_id LEFT JOIN batches b ON b.id = o.batch_id';

  /// Tất cả đơn của cửa hàng (mới nhất trước), kèm dòng bánh để tính tổng. Tự cập nhật.
  Stream<List<Order>> watchAll(String storeId) => _database.onChange(watchedTables).asyncMap((_) => loadAll(storeId));

  Future<List<Order>> loadAll(String storeId) async {
    final orders = await _database.getAll('$_orderSql WHERE o.store_id = ?', [storeId]);
    final items = await _loadItems('WHERE oi.store_id = ?', [storeId]);
    final result = [for (final o in orders) Order.fromRow(o, items[o['id']] ?? const [])];
    // Đơn vừa tạo trên máy (chưa có created_at từ server) lên đầu, rồi mới nhất trước.
    result.sort((a, b) {
      final ca = a.createdAt ?? '9999';
      final cb = b.createdAt ?? '9999';
      final byCreated = cb.compareTo(ca);
      return byCreated != 0 ? byCreated : b.code.compareTo(a.code);
    });
    return result;
  }

  /// Dữ liệu tab Đơn hàng: mọi đơn + các đợt của cửa hàng (để nhóm theo Đợt). Tự cập nhật.
  Stream<({List<Order> orders, Map<String, Batch> batches})> watchList(String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) async {
        final orders = await loadAll(storeId);
        final rows = await _database.getAll('SELECT * FROM batches WHERE store_id = ?', [storeId]);
        return (orders: orders, batches: {for (final r in rows) r['id'] as String: Batch.fromRow(r)});
      });

  /// Đơn của 1 khách (mới nhất trước) – lịch sử đơn trong chi tiết khách. Tự cập nhật.
  Stream<List<Order>> watchByCustomer(String customerId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadByCustomer(customerId));

  Future<List<Order>> loadByCustomer(String customerId) async {
    final rows = await _database.getAll('$_orderSql WHERE o.customer_id = ?', [customerId]);
    final items = await _loadItems('WHERE oi.order_id IN (SELECT id FROM orders WHERE customer_id = ?)', [customerId]);
    return [for (final o in rows) Order.fromRow(o, items[o['id']] ?? const [])]..sort(_newestFirst);
  }

  /// Đơn vừa tạo trên máy (chưa có created_at từ server) lên đầu, rồi mới nhất trước.
  static int _newestFirst(Order a, Order b) {
    final byCreated = (b.createdAt ?? '9999').compareTo(a.createdAt ?? '9999');
    return byCreated != 0 ? byCreated : b.code.compareTo(a.code);
  }

  /// Đơn CHƯA GIAO (Mới / Chờ giao / Treo) của 1 khách – để gợi ý khi tạo đơn mới.
  Future<List<Order>> loadPendingForCustomer(String storeId, String customerId) async {
    final orders = await loadAll(storeId);
    return orders.where((o) => o.customerId == customerId && isPendingOrderStatus(o.status.code)).toList();
  }

  /// Một đơn (null nếu đã bị xóa). Tự cập nhật.
  Stream<Order?> watchOne(String id) => _database.onChange(watchedTables).asyncMap((_) => loadOne(id));

  Future<Order?> loadOne(String id) async {
    final row = await _database.getOptional('$_orderSql WHERE o.id = ?', [id]);
    if (row == null) return null;
    final items = await _loadItems('WHERE oi.order_id = ?', [id]);
    return Order.fromRow(row, items[id] ?? const []);
  }

  /// Dòng bánh + topping, gom theo order_id.
  Future<Map<String, List<OrderItem>>> _loadItems(String where, List<Object?> params) async {
    final itemRows = await _database.getAll(
      'SELECT oi.* FROM order_items oi $where ORDER BY oi.created_at, oi.id',
      params,
    );
    final toppingRows = await _database.getAll(
      'SELECT t.* FROM order_item_toppings t JOIN order_items oi ON oi.id = t.order_item_id $where',
      params,
    );
    final toppings = <String, List<OrderItemTopping>>{};
    for (final t in toppingRows) {
      toppings.putIfAbsent(t['order_item_id'] as String, () => []).add(OrderItemTopping.fromRow(t));
    }
    final items = <String, List<OrderItem>>{};
    for (final r in itemRows) {
      items.putIfAbsent(r['order_id'] as String, () => []).add(OrderItem.fromRow(r, toppings[r['id']] ?? const []));
    }
    return items;
  }

  /// Nạp đơn có sẵn để sửa. Dòng cũ giữ giá đã lưu; kèm giá bảng giá hiện tại và
  /// trạng thái đang dùng của bánh / topping (bánh/topping đã ngừng vẫn hiện).
  Future<OrderDraft?> loadDraft(String id) async {
    final order = await loadOne(id);
    if (order == null) return null;
    final customer = await _database.getOptional('SELECT id, name, phone, address FROM customers WHERE id = ?', [
      order.customerId,
    ]);
    final productRows = await _database.getAll(
      'SELECT id, price, is_active FROM products WHERE id IN (SELECT product_id FROM order_items WHERE order_id = ?)',
      [id],
    );
    final products = {for (final p in productRows) p['id'] as String: p};
    final toppingRows = await _database.getAll(
      'SELECT id, is_active FROM toppings WHERE id IN (SELECT t.topping_id FROM order_item_toppings t '
      'JOIN order_items oi ON oi.id = t.order_item_id WHERE oi.order_id = ?)',
      [id],
    );
    final toppingActive = {for (final t in toppingRows) t['id'] as String: (t['is_active'] as int? ?? 1) != 0};

    return OrderDraft(
      id: order.id,
      code: order.code,
      status: order.status,
      customer: customer == null
          ? DraftCustomer(id: order.customerId, name: order.customerName ?? '(khách đã bị xóa)')
          : DraftCustomer(
              id: customer['id'] as String,
              name: customer['name'] as String? ?? '',
              phone: customer['phone'] as String?,
              address: customer['address'] as String?,
            ),
      method: order.deliveryMethod,
      address: order.deliveryAddress ?? '',
      shipper: order.shipperName ?? '',
      dueDate: order.dueDate,
      dueTime: order.dueTime,
      note: order.note ?? '',
      batchId: order.batchId,
      lines: [
        for (final item in order.items)
          LineDraft(
            id: item.id,
            productId: item.productId,
            productName: item.productName,
            listPrice: products[item.productId]?['price'] as int?,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
            note: item.note ?? '',
            productActive: (products[item.productId]?['is_active'] as int? ?? 0) != 0,
            toppings: [
              for (final t in item.toppings)
                ToppingDraft(
                  id: t.id,
                  toppingId: t.toppingId,
                  name: t.toppingName,
                  unitPrice: t.unitPrice,
                  portions: t.portions,
                  active: toppingActive[t.toppingId] ?? false,
                ),
            ],
          ),
      ],
    );
  }

  /// Lưu đơn (tạo mới hoặc sửa) trong 1 transaction: đơn + dòng bánh + topping.
  /// Trả về id đơn. Ném [StateError] nếu dữ liệu không hợp lệ.
  Future<String> save(
    OrderDraft draft, {
    required String storeId,
    required String userId,
    required String userName,
  }) async {
    final customer = draft.customer;
    if (customer == null) throw StateError('Đơn phải có khách hàng.');
    if (draft.lines.isEmpty) throw StateError('Đơn phải có ít nhất 1 dòng bánh.');
    if (!draft.status.editable) {
      throw StateError('Đơn "${draft.status.label}" chỉ được xem, không sửa được.');
    }
    final delivery = draft.method == DeliveryMethod.delivery;
    final address = delivery ? _nullIfEmpty(draft.address) : null;
    final shipper = delivery ? _nullIfEmpty(draft.shipper) : null;
    final dueDate = draft.dueDate == null ? null : dateKey(draft.dueDate!);
    final dueTime = draft.dueDate != null && isValidHhMm(draft.dueTime) ? draft.dueTime : null;

    return _database.writeTransaction((rawTx) async {
      final tx = _Tx(rawTx.execute, rawTx.getAll, rawTx.getOptional);
      final String orderId;
      // Chỉ đọc đợt khi tạo mới hoặc ĐỔI đợt (giữ đợt thì không đụng tới cờ / trạng thái – kể cả
      // khi đợt đó đã Hoàn thành).
      final batchChanged = draft.isNew || draft.batchId != draft.originalBatchId;
      final newBatchStatus = batchChanged ? await _batchStatus(tx, draft.batchId) : null;
      final lateFlag = newBatchStatus != null && lateAdditionFor(newBatchStatus) ? 1 : 0;
      if (draft.isNew) {
        orderId = newId();
        final code = await _uniqueCode(tx, storeId);
        await tx.execute(
          'INSERT INTO orders (id, store_id, code, customer_id, status, delivery_method, '
          'delivery_address, shipper_name, due_date, due_time, note, batch_id, is_late_addition, '
          'created_by, created_by_name) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            orderId,
            storeId,
            code,
            customer.id,
            // Tạo trong đợt Đang giao → Chờ giao (statusWhenAssigned).
            newBatchStatus == null
                ? OrderStatus.newOrder.code
                : statusWhenAssigned(OrderStatus.newOrder.code, newBatchStatus),
            draft.method.code,
            address,
            shipper,
            dueDate,
            dueTime,
            _nullIfEmpty(draft.note),
            draft.batchId,
            lateFlag,
            userId,
            userName,
          ],
        );
      } else {
        orderId = draft.id!;
        final current = await tx.getOptional('SELECT status FROM orders WHERE id = ?', [orderId]);
        if (current == null) throw StateError('Đơn này không còn (có thể đã bị xóa ở máy khác).');
        if (!OrderStatus.fromCode(current['status'] as String?).editable) {
          throw StateError('Đơn đã chuyển sang trạng thái chỉ xem ở máy khác, không sửa được.');
        }
        await tx.execute(
          'UPDATE orders SET customer_id = ?, delivery_method = ?, delivery_address = ?, '
          'shipper_name = ?, due_date = ?, due_time = ?, note = ? WHERE id = ?',
          [customer.id, draft.method.code, address, shipper, dueDate, dueTime, _nullIfEmpty(draft.note), orderId],
        );
        // Đổi đợt → tính lại cờ "Đơn đặt thêm" và trạng thái (rời đợt cũ: Chờ giao → Mới; vào đợt
        // Đang giao: Mới → Chờ giao) theo đợt mới; giữ đợt thì giữ nguyên.
        if (batchChanged) {
          await tx.execute('UPDATE orders SET batch_id = ?, is_late_addition = ?, status = ? WHERE id = ?', [
            draft.batchId,
            lateFlag,
            statusWhenBatchChanged(
              current['status'] as String? ?? '',
              hadBatch: draft.originalBatchId != null,
              newBatchStatus: newBatchStatus,
            ),
            orderId,
          ]);
        }
      }
      await _saveLines(tx, storeId, orderId, draft.lines);
      return orderId;
    });
  }

  /// So dòng trên máy với dòng trong form: xóa dòng bị bỏ, sửa dòng cũ, thêm dòng mới.
  Future<void> _saveLines(_Tx tx, String storeId, String orderId, List<LineDraft> lines) async {
    final existing = await tx.getAll('SELECT id FROM order_items WHERE order_id = ?', [orderId]);
    final keep = {for (final l in lines) ?l.id};
    for (final row in existing) {
      final id = row['id'] as String;
      if (!keep.contains(id)) {
        await tx.execute('DELETE FROM order_item_toppings WHERE order_item_id = ?', [id]);
        await tx.execute('DELETE FROM order_items WHERE id = ?', [id]);
      }
    }

    for (final line in lines) {
      final String itemId;
      if (line.id == null) {
        itemId = newId();
        // "Ảnh chụp" tên + giá lúc đặt.
        await tx.execute(
          'INSERT INTO order_items (id, store_id, order_id, product_id, product_name, unit_price, quantity, note) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            itemId,
            storeId,
            orderId,
            line.productId,
            line.productName,
            line.unitPrice,
            line.quantity,
            _nullIfEmpty(line.note),
          ],
        );
      } else {
        itemId = line.id!;
        await tx.execute('UPDATE order_items SET unit_price = ?, quantity = ?, note = ? WHERE id = ?', [
          line.unitPrice,
          line.quantity,
          _nullIfEmpty(line.note),
          itemId,
        ]);
      }
      await _saveToppings(tx, storeId, itemId, line.toppings);
    }
  }

  Future<void> _saveToppings(_Tx tx, String storeId, String itemId, List<ToppingDraft> toppings) async {
    final existing = await tx.getAll('SELECT id FROM order_item_toppings WHERE order_item_id = ?', [itemId]);
    final keep = {for (final t in toppings) ?t.id};
    for (final row in existing) {
      if (!keep.contains(row['id'])) {
        await tx.execute('DELETE FROM order_item_toppings WHERE id = ?', [row['id']]);
      }
    }
    for (final t in toppings) {
      if (t.id == null) {
        await tx.execute(
          'INSERT INTO order_item_toppings (id, store_id, order_item_id, topping_id, topping_name, unit_price, quantity) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [newId(), storeId, itemId, t.toppingId, t.name, t.unitPrice, t.portions],
        );
      } else {
        await tx.execute('UPDATE order_item_toppings SET quantity = ? WHERE id = ?', [t.portions, t.id]);
      }
    }
  }

  /// Đổi trạng thái đơn bằng 1 nút (bảng chuyển trạng thái: lib/core/calc/order_status_flow.dart),
  /// trong 1 transaction: kiểm tra lại trạng thái hiện tại (có thể đã đổi ở máy khác), ghi
  /// status + delivered_at + status_note. KHÔNG đổi cờ "Đơn đặt thêm", không đổi gán đợt.
  Future<void> changeStatus(
    String orderId,
    OrderAction action, {
    DateTime? deliveredAtUtc,
    String? note,
    DateTime? now,
  }) => _database.writeTransaction((tx) async {
    final row = await tx.getOptional('SELECT status FROM orders WHERE id = ?', [orderId]);
    if (row == null) throw StateError('Đơn này không còn (có thể đã bị xóa ở máy khác).');
    final current = row['status'] as String? ?? '';
    if (!canApply(current, action)) {
      throw StateError(
        'Đơn đang ở trạng thái "${OrderStatus.fromCode(current).label}" (có thể vừa đổi ở máy khác) '
        '– không "${action.label}" được.',
      );
    }
    final change = applyAction(action, now: now ?? DateTime.now().toUtc(), deliveredAtUtc: deliveredAtUtc, note: note);
    await tx.execute('UPDATE orders SET status = ?, delivered_at = ?, status_note = ? WHERE id = ?', [
      change.status,
      change.deliveredAt?.toIso8601String(),
      change.statusNote,
      orderId,
    ]);
  });

  /// Giao NHIỀU đơn cùng lúc (thẻ giao 1 khách, bước 3.6d) trong 1 transaction: chỉ đơn đang
  /// Chờ giao (bảng chuyển trạng thái), đơn khác bỏ qua. Trả về số đơn đã chuyển Đã giao.
  Future<int> deliverMany(Iterable<String> orderIds, {required DateTime deliveredAtUtc}) =>
      _applyMany(orderIds, OrderAction.deliver, deliveredAtUtc: deliveredAtUtc);

  /// Hoàn tác giao NHIỀU đơn (về Chờ giao, xóa giờ giao) trong 1 transaction; đơn không ở
  /// Đã giao bỏ qua. Trả về số đơn đã hoàn tác.
  Future<int> undoDeliveryMany(Iterable<String> orderIds) => _applyMany(orderIds, OrderAction.undoDelivery);

  Future<int> _applyMany(Iterable<String> orderIds, OrderAction action, {DateTime? deliveredAtUtc}) =>
      _database.writeTransaction((tx) async {
        final now = DateTime.now().toUtc();
        var count = 0;
        for (final id in orderIds) {
          final row = await tx.getOptional('SELECT status FROM orders WHERE id = ?', [id]);
          if (row == null || !canApply(row['status'] as String? ?? '', action)) continue;
          final change = applyAction(action, now: now, deliveredAtUtc: deliveredAtUtc);
          await tx.execute('UPDATE orders SET status = ?, delivered_at = ?, status_note = ? WHERE id = ?', [
            change.status,
            change.deliveredAt?.toIso8601String(),
            change.statusNote,
            id,
          ]);
          count++;
        }
        return count;
      });

  /// Xóa đơn kèm dòng bánh + topping (1 transaction) – CHỈ khi đơn chưa có lần trả nào
  /// (kiểm tra lại trong transaction). Có thanh toán → [StateError]: hãy Hủy thay vì xóa.
  Future<void> delete(String orderId) => _database.writeTransaction((tx) async {
    final paid = await tx.get('SELECT COUNT(*) AS n FROM payments WHERE order_id = ?', [orderId]);
    if (((paid['n'] as num?) ?? 0) > 0) {
      throw StateError('Đơn đã có thanh toán – hãy Hủy thay vì xóa.');
    }
    await tx.execute(
      'DELETE FROM order_item_toppings WHERE order_item_id IN (SELECT id FROM order_items WHERE order_id = ?)',
      [orderId],
    );
    await tx.execute('DELETE FROM order_items WHERE order_id = ?', [orderId]);
    await tx.execute('DELETE FROM orders WHERE id = ?', [orderId]);
  });

  /// Trạng thái đợt [batchId] (null = không gán đợt). Đợt không còn → [StateError].
  /// Đợt Hoàn thành: [lateAdditionFor] sẽ ném [StateError] (không nhận đơn).
  Future<BatchStatus?> _batchStatus(_Tx tx, String? batchId) async {
    if (batchId == null) return null;
    final row = await tx.getOptional('SELECT status FROM batches WHERE id = ?', [batchId]);
    if (row == null) throw StateError('Đợt bánh đã chọn không còn (có thể đã bị xóa ở máy khác).');
    return BatchStatus.fromCode(row['status'] as String?);
  }

  /// Mã đơn chưa có trong cửa hàng (trên máy). Trùng với máy khác thì server tự đổi.
  Future<String> _uniqueCode(_Tx tx, String storeId) async {
    for (var i = 0; i < 20; i++) {
      final code = generateOrderCode();
      final row = await tx.getOptional('SELECT 1 AS x FROM orders WHERE store_id = ? AND code = ?', [storeId, code]);
      if (row == null) return code;
    }
    return generateOrderCode();
  }

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}

/// Các lệnh của 1 transaction (bọc lại để không phụ thuộc kiểu nội bộ của sqlite_async).
class _Tx {
  _Tx(this.execute, this.getAll, this.getOptional);
  final Future<Object?> Function(String sql, [List<Object?> parameters]) execute;
  final Future<List<Map<String, dynamic>>> Function(String sql, [List<Object?> parameters]) getAll;
  final Future<Map<String, dynamic>?> Function(String sql, [List<Object?> parameters]) getOptional;
}
