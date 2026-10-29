import '../../../core/calc/order_calc.dart';
import 'order.dart';

/// Khách đã chọn trong form đơn.
class DraftCustomer {
  const DraftCustomer({required this.id, required this.name, this.phone, this.address});
  final String id;
  final String name;
  final String? phone;
  final String? address;
}

/// Topping đang sửa trong 1 dòng.
class ToppingDraft {
  ToppingDraft({
    this.id,
    required this.toppingId,
    required this.name,
    required this.unitPrice,
    this.portions = 1,
    this.active = true,
  });

  /// id dòng order_item_toppings (null = topping mới thêm).
  final String? id;
  final String toppingId;
  final String name;

  /// Giá 1 phần: dòng cũ giữ giá đã lưu, topping mới lấy giá hiện tại.
  final int unitPrice;
  int portions;

  /// Topping còn đang dùng trong danh mục.
  final bool active;

  ToppingDraft copy() => ToppingDraft(
        id: id,
        toppingId: toppingId,
        name: name,
        unitPrice: unitPrice,
        portions: portions,
        active: active,
      );
}

/// Dòng bánh đang sửa.
class LineDraft {
  LineDraft({
    this.id,
    required this.productId,
    required this.productName,
    required this.listPrice,
    required this.unitPrice,
    this.quantity = 1,
    this.note = '',
    List<ToppingDraft>? toppings,
    this.productActive = true,
  }) : toppings = toppings ?? [];

  /// id dòng order_items (null = dòng mới thêm).
  final String? id;
  final String productId;
  final String productName;

  /// Giá hiện tại trong bảng giá (null nếu bánh đã bị xóa khỏi danh mục).
  final int? listPrice;

  /// Giá 1 cái của dòng: dòng cũ giữ giá đã lưu; dòng mới = bảng giá; sửa được.
  int unitPrice;
  int quantity;
  String note;
  final List<ToppingDraft> toppings;
  final bool productActive;

  /// Khác bảng giá → nhãn "Giá riêng".
  bool get isCustomPrice => listPrice != null && unitPrice != listPrice;

  OrderLineCharge get charge => OrderLineCharge(
        quantity: quantity,
        unitPrice: unitPrice,
        toppings: [for (final t in toppings) ToppingCharge(t.unitPrice, t.portions)],
      );

  int get total => lineTotal(charge);

  LineDraft copy() => LineDraft(
        id: id,
        productId: productId,
        productName: productName,
        listPrice: listPrice,
        unitPrice: unitPrice,
        quantity: quantity,
        note: note,
        toppings: [for (final t in toppings) t.copy()],
        productActive: productActive,
      );
}

/// Toàn bộ đơn đang tạo / sửa.
class OrderDraft {
  OrderDraft({
    this.id,
    this.code,
    this.status = OrderStatus.newOrder,
    this.customer,
    this.method = DeliveryMethod.pickup,
    this.address = '',
    this.shipper = '',
    this.dueDate,
    this.dueTime,
    this.note = '',
    this.batchId,
    List<LineDraft>? lines,
  })  : originalBatchId = batchId,
        lines = lines ?? [];

  /// null = đơn mới.
  final String? id;
  final String? code;
  final OrderStatus status;
  DraftCustomer? customer;
  DeliveryMethod method;
  String address;
  String shipper;
  DateTime? dueDate;

  /// "HH:mm" hoặc null.
  String? dueTime;
  String note;

  /// Đợt đang chọn (null = chưa gán đợt).
  String? batchId;

  /// Đợt lúc mở form – đổi đợt thì tính lại cờ "Đơn đặt thêm" theo đợt mới.
  final String? originalBatchId;
  final List<LineDraft> lines;

  bool get isNew => id == null;

  int get total => orderTotal(lines.map((l) => l.charge));
}
