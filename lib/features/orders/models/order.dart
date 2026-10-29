import '../../../core/calc/order_calc.dart';
import '../../../core/utils/vn_date.dart';

/// Trạng thái đơn (orders.status).
enum OrderStatus {
  newOrder('new', 'Mới'),
  awaitingDelivery('awaiting_delivery', 'Chờ giao'),
  delivered('delivered', 'Đã giao'),
  onHold('on_hold', 'Treo'),
  cancelled('cancelled', 'Hủy');

  const OrderStatus(this.code, this.label);
  final String code;
  final String label;

  static OrderStatus fromCode(String? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => OrderStatus.newOrder);

  /// Được sửa khi Mới / Chờ giao / Treo. Đã giao / Hủy thì chỉ xem.
  bool get editable => this == newOrder || this == awaitingDelivery || this == onHold;
}

/// Hình thức nhận (orders.delivery_method).
enum DeliveryMethod {
  delivery('delivery', 'Giao tận nơi'),
  pickup('pickup', 'Khách tới lấy');

  const DeliveryMethod(this.code, this.label);
  final String code;
  final String label;

  static DeliveryMethod fromCode(String? code) =>
      values.firstWhere((m) => m.code == code, orElse: () => DeliveryMethod.pickup);
}

/// Topping trên 1 dòng bánh (order_item_toppings) – "ảnh chụp" tên + giá lúc đặt.
class OrderItemTopping {
  const OrderItemTopping({
    required this.id,
    required this.toppingId,
    required this.toppingName,
    required this.unitPrice,
    required this.portions,
  });

  factory OrderItemTopping.fromRow(Map<String, dynamic> r) => OrderItemTopping(
        id: r['id'] as String,
        toppingId: r['topping_id'] as String? ?? '',
        toppingName: r['topping_name'] as String? ?? '',
        unitPrice: r['unit_price'] as int? ?? 0,
        portions: r['quantity'] as int? ?? 1,
      );

  final String id;
  final String toppingId;
  final String toppingName;

  /// Giá 1 phần lúc đặt.
  final int unitPrice;

  /// Số phần cho MỖI bánh.
  final int portions;
}

/// Một dòng bánh (order_items) – "ảnh chụp" tên + giá lúc đặt.
class OrderItem {
  const OrderItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    this.note,
    this.toppings = const [],
  });

  factory OrderItem.fromRow(Map<String, dynamic> r, List<OrderItemTopping> toppings) => OrderItem(
        id: r['id'] as String,
        productId: r['product_id'] as String? ?? '',
        productName: r['product_name'] as String? ?? '',
        unitPrice: r['unit_price'] as int? ?? 0,
        quantity: r['quantity'] as int? ?? 1,
        note: r['note'] as String?,
        toppings: toppings,
      );

  final String id;
  final String productId;
  final String productName;
  final int unitPrice;
  final int quantity;
  final String? note;
  final List<OrderItemTopping> toppings;

  OrderLineCharge get charge => OrderLineCharge(
        quantity: quantity,
        unitPrice: unitPrice,
        toppings: [for (final t in toppings) ToppingCharge(t.unitPrice, t.portions)],
      );

  int get total => lineTotal(charge);
}

/// Đơn hàng kèm dòng bánh (đủ cho danh sách và chi tiết).
class Order {
  const Order({
    required this.id,
    required this.code,
    required this.status,
    required this.deliveryMethod,
    required this.customerId,
    this.customerName,
    this.customerPhone,
    this.deliveryAddress,
    this.shipperName,
    this.dueDate,
    this.dueTime,
    this.note,
    this.createdByName,
    this.createdAt,
    this.items = const [],
  });

  factory Order.fromRow(Map<String, dynamic> r, List<OrderItem> items) => Order(
        id: r['id'] as String,
        code: r['code'] as String? ?? '',
        status: OrderStatus.fromCode(r['status'] as String?),
        deliveryMethod: DeliveryMethod.fromCode(r['delivery_method'] as String?),
        customerId: r['customer_id'] as String? ?? '',
        customerName: r['customer_name'] as String?,
        customerPhone: r['customer_phone'] as String?,
        deliveryAddress: r['delivery_address'] as String?,
        shipperName: r['shipper_name'] as String?,
        dueDate: parseDateKey(r['due_date'] as String?),
        dueTime: r['due_time'] as String?,
        note: r['note'] as String?,
        createdByName: r['created_by_name'] as String?,
        createdAt: r['created_at'] as String?,
        items: items,
      );

  final String id;
  final String code;
  final OrderStatus status;
  final DeliveryMethod deliveryMethod;
  final String customerId;
  final String? customerName;
  final String? customerPhone;
  final String? deliveryAddress;
  final String? shipperName;
  final DateTime? dueDate;
  final String? dueTime;
  final String? note;
  final String? createdByName;

  /// Server đặt khi đồng bộ; đơn vừa tạo trên máy (chưa gửi) thì null.
  final String? createdAt;
  final List<OrderItem> items;

  /// Tổng đơn (bộ tính lib/core/calc/order_calc.dart).
  int get total => orderTotal(items.map((i) => i.charge));

  /// "Thứ Bảy, 25/10 – 14:30" hoặc null.
  String? get dueText => formatDueDate(dueDate, dueTime);
}
