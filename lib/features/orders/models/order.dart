import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/order_calc.dart';
import '../../../core/theme/batch_palette.dart';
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

  /// Đơn hợp lệ (không Treo / Hủy) – được tính vào tổng bánh, tiền, nguyên liệu.
  bool get isValid => isValidOrderStatus(code);

  /// Gom vào đợt được (Mới / Chờ giao).
  bool get assignable => isAssignableOrderStatus(code);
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
    this.batchId,
    this.batchName,
    this.batchStatus,
    this.batchColorIndex,
    this.paidAmount = 0,
    this.deliveredAt,
    this.statusNote,
    this.isLateAddition = false,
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
    batchId: r['batch_id'] as String?,
    batchName: r['batch_name'] as String?,
    batchStatus: r['batch_status'] == null ? null : BatchStatus.fromCode(r['batch_status'] as String?),
    batchColorIndex: r['batch_color_index'] as int?,
    paidAmount: (r['paid_amount'] as num?)?.toInt() ?? 0,
    deliveredAt: parseTimestamp(r['delivered_at'] as String?),
    statusNote: r['status_note'] as String?,
    isLateAddition: (r['is_late_addition'] as int? ?? 0) != 0,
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

  /// Đợt bánh (null = chưa gán đợt). [batchName] null nếu đợt không còn trên máy.
  final String? batchId;
  final String? batchName;

  /// Trạng thái đợt của đơn (null = chưa gán / đợt không còn trên máy).
  final BatchStatus? batchStatus;

  /// Màu đã lưu của đợt (null = đợt cũ chưa chọn màu → màu suy ra từ id).
  final int? batchColorIndex;

  /// Màu đợt cho nhãn tên đợt / nền dòng (null = chưa gán đợt).
  BatchColor? get batchColor => batchId == null
      ? null
      : batchColorAt(effectiveColorIndex(batchId!, batchColorIndex, paletteSize: batchPalette.length));

  /// "Đơn đặt thêm": gán vào đợt khi đợt đã từ Nấu bánh trở đi.
  final bool isLateAddition;
  final List<OrderItem> items;

  /// Tổng đơn (bộ tính lib/core/calc/order_calc.dart).
  int get total => orderTotal(items.map((i) => i.charge));

  /// Tổng đã trả (Σ payments.amount, nạp sẵn bằng truy vấn con).
  final int paidAmount;

  /// Trạng thái thanh toán tự tính (order_calc.paymentStatusOf).
  PaymentStatus get paymentStatus => paymentStatusOf(total, paidAmount);

  /// Còn lại = tổng − đã trả (âm nếu trả dư).
  int get remaining => amountRemaining(total, paidAmount);

  /// Còn PHẢI THU: đơn Treo / Hủy (không hợp lệ) → 0, không tính vào tổng; trả dư → 0.
  int get amountDue => !status.isValid || remaining < 0 ? 0 : remaining;

  /// Thời điểm giao (UTC) – ghi khi chuyển "Đã giao" (migration 0010).
  final DateTime? deliveredAt;

  /// Lý do Treo / Hủy (không bắt buộc – migration 0010).
  final String? statusNote;

  /// Tổng số bánh của đơn.
  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);

  /// "10 Bánh tét, 5 Bánh ú".
  String get itemsText => items.map((i) => '${i.quantity} ${i.productName}').join(', ');

  /// Đầu vào cho bộ tính đợt (lib/core/calc/batch_calc.dart).
  BatchOrderInput get batchInput => BatchOrderInput(
    statusCode: status.code,
    isLateAddition: isLateAddition,
    lines: [
      for (final i in items)
        BatchLineInput(
          productId: i.productId,
          name: i.productName,
          quantity: i.quantity,
          unitPrice: i.unitPrice,
          toppings: [
            for (final t in i.toppings)
              BatchToppingInput(
                toppingId: t.toppingId,
                name: t.toppingName,
                unitPrice: t.unitPrice,
                portionsPerItem: t.portions,
              ),
          ],
        ),
    ],
  );

  /// "Thứ Bảy, 25/10 – 14:30" hoặc null.
  String? get dueText => formatDueDate(dueDate, dueTime);
}
