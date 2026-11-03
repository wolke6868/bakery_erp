// CHẾ ĐỘ GIAO BÁNH (bước 3.6d) – hàm thuần: tiến độ, tách tab Giao tận nơi / Khách tới lấy,
// gom THẺ GIAO theo khách, tìm nhanh, tóm tắt bánh. Tiền: order_calc (qua Order). Không lưu gì.

import '../../../core/calc/order_calc.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../orders/models/order.dart';
import '../../orders/models/order_list.dart' show compareOrdersByDue;

/// Tiến độ giao của đợt (CHỈ đơn hợp lệ): "Đã giao X/Y đơn · Đã thu A / B đ".
class DeliveryProgress {
  const DeliveryProgress({required this.delivered, required this.orders, required this.paid, required this.total});

  factory DeliveryProgress.of(Iterable<Order> orders) {
    var delivered = 0;
    var count = 0;
    var paid = 0;
    var total = 0;
    for (final o in orders.where((o) => o.status.isValid)) {
      count++;
      if (o.status == OrderStatus.delivered) delivered++;
      paid += o.paidAmount;
      total += o.total;
    }
    return DeliveryProgress(delivered: delivered, orders: count, paid: paid, total: total);
  }

  final int delivered;
  final int orders;
  final int paid;
  final int total;

  /// 0..1 cho thanh tiến độ (đợt không có đơn → 0).
  double get ratio => orders == 0 ? 0 : delivered / orders;
}

/// Một THẺ GIAO = các đơn HỢP LỆ của 1 khách, cùng hình thức nhận, trong đợt.
class DeliveryCard {
  DeliveryCard(this.orders) : assert(orders.isNotEmpty);

  /// Đã sắp theo ngày giờ hẹn.
  final List<Order> orders;

  Order get first => orders.first;
  String get customerId => first.customerId;
  String get customerName => first.customerName ?? '(khách đã bị xóa)';
  String? get phone => first.customerPhone;
  DeliveryMethod get method => first.deliveryMethod;

  /// Địa chỉ giao (đơn đầu tiên có địa chỉ).
  String? get address {
    for (final o in orders) {
      final a = o.deliveryAddress?.trim();
      if (a != null && a.isNotEmpty) return a;
    }
    return null;
  }

  /// Ngày giờ hẹn sớm nhất (đơn đầu sau khi sắp).
  String? get dueText => first.dueText;

  /// Tên người giao (bỏ trùng).
  List<String> get shippers => {
    for (final o in orders)
      if (o.shipperName?.trim().isNotEmpty ?? false) o.shipperName!.trim(),
  }.toList();

  int get total => orders.fold(0, (n, o) => n + o.total);
  int get paid => orders.fold(0, (n, o) => n + o.paidAmount);

  /// Thanh toán CỘNG DỒN các đơn của thẻ.
  PaymentStatus get paymentStatus => paymentStatusOf(total, paid);

  /// Còn phải thu (cộng dồn; không âm).
  int get due => orders.fold(0, (n, o) => n + o.amountDue);

  /// Đơn còn nợ (để "Thu tiền").
  List<Order> get ordersOwing => orders.where((o) => o.amountDue > 0).toList();

  /// Đơn Chờ giao (để "Đã giao").
  List<Order> get awaiting => orders.where((o) => o.status == OrderStatus.awaitingDelivery).toList();

  /// Đơn Đã giao (để "Hoàn tác giao").
  List<Order> get deliveredOrders => orders.where((o) => o.status == OrderStatus.delivered).toList();

  /// Thẻ đã giao xong = mọi đơn hợp lệ của thẻ đều Đã giao.
  bool get isDone => orders.every((o) => o.status == OrderStatus.delivered);

  /// Giờ giao muộn nhất (thẻ đã giao).
  DateTime? get deliveredAt {
    DateTime? latest;
    for (final o in orders) {
      final d = o.deliveredAt;
      if (d != null && (latest == null || d.isAfter(latest))) latest = d;
    }
    return latest;
  }

  bool get hasLateAddition => orders.any((o) => o.isLateAddition);

  /// "10 Bánh tét nhân đậu (+ Trứng muối ×2), 5 Bánh tét nhân chuối".
  String get itemsSummary => orders.expand((o) => o.items).map(itemSummary).join(', ');

  /// Ghi chú đơn + ghi chú dòng bánh (hiển thị nổi bật).
  List<String> get notes => [
    for (final o in orders) ...[
      if (o.note?.trim().isNotEmpty ?? false) o.note!.trim(),
      for (final i in o.items)
        if (i.note?.trim().isNotEmpty ?? false) '${i.productName}: ${i.note!.trim()}',
    ],
  ];
}

/// "10 Bánh tét nhân đậu (+ Trứng muối ×2, Lạp xưởng ×1)".
String itemSummary(OrderItem item) {
  final toppings = item.toppings.map((t) => '${t.toppingName} ×${t.portions}').join(', ');
  return '${item.quantity} ${item.productName}${toppings.isEmpty ? '' : ' (+ $toppings)'}';
}

/// 1 tab (Giao tận nơi / Khách tới lấy).
class DeliveryTab {
  const DeliveryTab({required this.pending, required this.done});

  /// Còn đơn chưa giao – ở trên.
  final List<DeliveryCard> pending;

  /// Đã giao xong – thu gọn ở dưới.
  final List<DeliveryCard> done;

  /// Số thẻ (khách) của tab.
  int get count => pending.length + done.length;
}

/// Bảng giao của đợt.
class DeliveryBoardData {
  const DeliveryBoardData({
    required this.progress,
    required this.delivery,
    required this.pickup,
    required this.invalid,
  });

  /// Tiến độ của CẢ đợt (không phụ thuộc ô tìm).
  final DeliveryProgress progress;
  final DeliveryTab delivery;
  final DeliveryTab pickup;

  /// Đơn Treo / Hủy (không hiện thẻ, chỉ 1 dòng "N đơn Treo/Hủy – xem").
  final List<Order> invalid;
}

/// Thẻ có khớp ô tìm (tên khách không dấu / SĐT) không.
bool matchesDeliverySearch(DeliveryCard card, String query) =>
    matchesSearch(query, texts: [card.customerName], phones: [card.phone]);

/// Dựng bảng giao: gom đơn HỢP LỆ theo (khách, hình thức nhận) thành thẻ; thẻ chưa giao xong ở
/// "pending", xong ở "done"; sắp theo ngày giờ hẹn sớm nhất rồi tên khách. Đơn Treo / Hủy → [invalid].
DeliveryBoardData buildDeliveryBoard(List<Order> orders, {String query = ''}) {
  final valid = orders.where((o) => o.status.isValid).toList()..sort(compareOrdersByDue);
  final groups = <String, List<Order>>{};
  for (final o in valid) {
    groups.putIfAbsent('${o.customerId}|${o.deliveryMethod.code}', () => []).add(o);
  }
  final cards = [for (final g in groups.values) DeliveryCard(g)]
    ..sort((a, b) {
      final byDue = compareOrdersByDue(a.first, b.first);
      return byDue != 0 ? byDue : compareVietnamese(a.customerName, b.customerName);
    });
  final shown = cards.where((c) => matchesDeliverySearch(c, query));

  DeliveryTab tab(DeliveryMethod m) {
    final ofMethod = shown.where((c) => c.method == m);
    return DeliveryTab(
      pending: ofMethod.where((c) => !c.isDone).toList(),
      done: ofMethod.where((c) => c.isDone).toList(),
    );
  }

  return DeliveryBoardData(
    progress: DeliveryProgress.of(orders),
    delivery: tab(DeliveryMethod.delivery),
    pickup: tab(DeliveryMethod.pickup),
    invalid: orders.where((o) => !o.status.isValid).toList(),
  );
}
