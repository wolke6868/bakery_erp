// DANH SÁCH ĐƠN (bước 3.4) – hàm thuần: lọc, tìm, nhóm theo Đợt, sắp xếp, quá hẹn, tóm tắt.
// Tiền: lib/core/calc/order_calc.dart (qua Order.total). Ngày giờ: lib/core/utils/vn_date.dart.

import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/order_calc.dart';
import '../../../core/theme/batch_palette.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_date.dart';
import '../../batches/models/batch.dart';
import 'order.dart';

/// Bộ lọc trạng thái (chip, chọn 1).
enum OrderFilter {
  /// Mới + Chờ giao (MẶC ĐỊNH).
  active('Đang xử lý'),
  onHold('Treo'),
  delivered('Đã giao'),
  cancelled('Đã hủy'),
  all('Tất cả');

  const OrderFilter(this.label);
  final String label;

  bool matches(OrderStatus s) => switch (this) {
    OrderFilter.active => s == OrderStatus.newOrder || s == OrderStatus.awaitingDelivery,
    OrderFilter.onHold => s == OrderStatus.onHold,
    OrderFilter.delivered => s == OrderStatus.delivered,
    OrderFilter.cancelled => s == OrderStatus.cancelled,
    OrderFilter.all => true,
  };
}

/// Ô tìm: mã đơn (một phần, không phân biệt hoa thường, ví dụ "7kq"), tên khách không dấu, SĐT.
bool matchesOrderSearch(Order order, String query) =>
    matchesSearch(query, texts: [order.code, order.customerName], phones: [order.customerPhone]);

/// Đơn chưa giao (Mới / Chờ giao / Treo) có giờ hẹn đã qua → ngày hẹn hiện màu đỏ.
/// Không có giờ: quá hẹn khi đã sang ngày hôm sau (giờ Việt Nam).
bool isOverdue(Order order, {DateTime? utcNow}) {
  final date = order.dueDate;
  if (date == null || !isPendingOrderStatus(order.status.code)) return false;
  final now = vnNow(utcNow);
  final time = order.dueTime;
  final due = isValidHhMm(time)
      ? DateTime.utc(date.year, date.month, date.day, int.parse(time!.substring(0, 2)), int.parse(time.substring(3)))
      : DateTime.utc(date.year, date.month, date.day + 1);
  return now.isAfter(due);
}

/// So 2 đơn trong 1 nhóm: theo ngày giờ hẹn (không có giờ xếp cuối ngày đó; không có ngày
/// hẹn xếp cuối), rồi theo giờ tạo (cũ trước; đơn vừa tạo trên máy chưa có giờ → cuối).
int compareOrdersByDue(Order a, Order b) {
  final da = a.dueDate;
  final db = b.dueDate;
  if (da == null || db == null) {
    if (da != db) return da == null ? 1 : -1;
  } else {
    final byDate = da.compareTo(db);
    if (byDate != 0) return byDate;
    final ta = isValidHhMm(a.dueTime) ? a.dueTime! : '99:99';
    final tb = isValidHhMm(b.dueTime) ? b.dueTime! : '99:99';
    final byTime = ta.compareTo(tb);
    if (byTime != 0) return byTime;
  }
  final ca = a.createdAt ?? '9999';
  final cb = b.createdAt ?? '9999';
  final byCreated = ca.compareTo(cb);
  return byCreated != 0 ? byCreated : a.code.compareTo(b.code);
}

/// Tóm tắt "12 đơn · 85 bánh · 10.250.000 đ".
class OrderTotals {
  const OrderTotals(this.count, this.items, this.amount, [this.paid = 0, this.due = 0, this.invalidCount = 0]);

  /// Đơn Treo / Hủy (không hợp lệ) KHÔNG tính vào số bánh, tiền, còn phải thu – chỉ đếm riêng.
  /// "Đã thu" tính mọi đơn (tiền thật đã nhận, kể cả đơn Treo / Hủy chưa hoàn).
  factory OrderTotals.of(Iterable<Order> orders) {
    var count = 0;
    var items = 0;
    var amount = 0;
    var paid = 0;
    var due = 0;
    var invalid = 0;
    for (final o in orders) {
      count++;
      paid += o.paidAmount;
      if (!o.status.isValid) {
        invalid++;
        continue;
      }
      items += o.itemCount;
      amount += o.total;
      due += o.amountDue;
    }
    return OrderTotals(count, items, amount, paid, due, invalid);
  }

  /// Số đơn (kể cả Treo / Hủy).
  final int count;

  /// Số bánh / tổng tiền của đơn hợp lệ.
  final int items;
  final int amount;

  /// Đã thu (Σ đã trả).
  final int paid;

  /// Còn phải thu (Σ Order.amountDue: đơn Treo / Hủy và tiền trả dư không tính).
  final int due;

  /// Số đơn Treo / Hủy (không tính vào tổng).
  final int invalidCount;
}

/// Bộ lọc thanh toán (hàng chip thứ hai; kết hợp với lọc trạng thái + tìm).
enum PaymentFilter {
  all('Tất cả'),
  unpaid('Chưa trả'),
  deposit('Đã cọc'),
  paid('Đã trả đủ'),

  /// Chip chỉ hiện khi có ít nhất 1 đơn trả dư.
  overpaid('Trả dư');

  const PaymentFilter(this.label);
  final String label;

  bool matches(PaymentStatus s) => switch (this) {
    PaymentFilter.all => true,
    PaymentFilter.unpaid => s == PaymentStatus.unpaid,
    PaymentFilter.deposit => s == PaymentStatus.deposit,
    PaymentFilter.paid => s == PaymentStatus.paid,
    PaymentFilter.overpaid => s == PaymentStatus.overpaid,
  };
}

/// Một nhóm trong danh sách: "Chưa gán đợt" ([batch] = null và [batchId] = null) hoặc 1 đợt.
class OrderGroup {
  OrderGroup({required this.batchId, required this.batch, required this.orders}) : totals = OrderTotals.of(orders);

  /// null = nhóm "Chưa gán đợt".
  final String? batchId;

  /// Thông tin đợt (null nếu chưa gán, hoặc đợt không còn trên máy).
  final Batch? batch;

  /// Đơn trong nhóm, đã sắp theo [compareOrdersByDue].
  final List<Order> orders;
  final OrderTotals totals;

  bool get isUnassigned => batchId == null;

  /// Khóa nhớ thu / mở nhóm.
  String get key => batchId ?? '_unassigned';

  /// Màu nhóm: màu đợt (đã lưu hoặc suy ra từ id); "Chưa gán đợt" = xám cố định.
  BatchColor get color =>
      isUnassigned ? unassignedColor : (batch?.color ?? orders.first.batchColor ?? unassignedColor);

  /// Nhóm Hoàn thành thu gọn mặc định.
  bool get collapsedByDefault => batch?.status == BatchStatus.completed;
}

/// Hạng của nhóm: Chưa gán (0) → đợt đang chạy (1) → đợt Hoàn thành (2).
int _rank(OrderGroup g) => g.isUnassigned ? 0 : (g.batch?.status == BatchStatus.completed ? 2 : 1);

/// So 2 nhóm: theo hạng; cùng hạng: ngày giao dự kiến gần nhất trước (không có ngày xếp
/// sau), rồi theo giờ tạo đợt (cũ trước; đợt vừa tạo trên máy → cuối), rồi theo tên.
int compareGroups(OrderGroup a, OrderGroup b) {
  final byRank = _rank(a).compareTo(_rank(b));
  if (byRank != 0) return byRank;
  final ea = a.batch?.expectedDate;
  final eb = b.batch?.expectedDate;
  if (ea == null || eb == null) {
    if (ea != eb) return ea == null ? 1 : -1;
  } else {
    final byDate = ea.compareTo(eb);
    if (byDate != 0) return byDate;
  }
  final ca = a.batch?.createdAt ?? '9999';
  final cb = b.batch?.createdAt ?? '9999';
  final byCreated = ca.compareTo(cb);
  if (byCreated != 0) return byCreated;
  return compareVietnamese(a.batch?.name ?? '', b.batch?.name ?? '');
}

/// Kết quả lọc + tìm + nhóm của tab Đơn hàng.
class OrderListView {
  const OrderListView({
    required this.groups,
    required this.totals,
    required this.filterCounts,
    this.paymentCounts = const {},
  });

  /// Chỉ nhóm còn đơn sau khi lọc + tìm, đã sắp theo [compareGroups].
  final List<OrderGroup> groups;

  /// Tóm tắt theo bộ lọc + tìm hiện tại.
  final OrderTotals totals;

  /// Số đơn của từng chip lọc trạng thái (theo chữ đang tìm + lọc thanh toán đang chọn).
  final Map<OrderFilter, int> filterCounts;

  /// Số đơn của từng chip lọc thanh toán (theo chữ đang tìm + lọc trạng thái đang chọn).
  final Map<PaymentFilter, int> paymentCounts;
}

/// Lọc theo trạng thái [filter] + thanh toán [payment], tìm theo [query], nhóm theo Đợt
/// ([batches]: id → đợt).
OrderListView buildOrderList(
  List<Order> orders,
  Map<String, Batch> batches, {
  OrderFilter filter = OrderFilter.active,
  PaymentFilter payment = PaymentFilter.all,
  String query = '',
}) {
  final searched = query.trim().isEmpty ? orders : orders.where((o) => matchesOrderSearch(o, query)).toList();
  final byPayment = searched.where((o) => payment.matches(o.paymentStatus)).toList();
  final byStatus = searched.where((o) => filter.matches(o.status)).toList();
  final counts = {for (final f in OrderFilter.values) f: byPayment.where((o) => f.matches(o.status)).length};
  final paymentCounts = {
    for (final p in PaymentFilter.values) p: byStatus.where((o) => p.matches(o.paymentStatus)).length,
  };
  final shown = byStatus.where((o) => payment.matches(o.paymentStatus));

  final byBatch = <String?, List<Order>>{};
  for (final o in shown) {
    byBatch.putIfAbsent(o.batchId, () => []).add(o);
  }
  final groups = [
    for (final e in byBatch.entries)
      OrderGroup(
        batchId: e.key,
        batch: e.key == null ? null : batches[e.key],
        orders: e.value..sort(compareOrdersByDue),
      ),
  ]..sort(compareGroups);

  return OrderListView(
    groups: groups,
    totals: OrderTotals.of(groups.expand((g) => g.orders)),
    filterCounts: counts,
    paymentCounts: paymentCounts,
  );
}
