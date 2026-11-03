import '../../../core/calc/purchase_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/utils/vn_date.dart';

/// 1 dòng mua (purchase_items) kèm thông tin nguyên liệu để hiển thị.
class PurchaseItem {
  const PurchaseItem({
    required this.id,
    required this.purchaseId,
    required this.ingredientId,
    required this.ingredientName,
    required this.kind,
    required this.purchaseUnit,
    required this.quantity,
    required this.factor,
    required this.totalPrice,
  });

  factory PurchaseItem.fromRow(Map<String, dynamic> r) => PurchaseItem(
    id: r['id'] as String,
    purchaseId: r['purchase_id'] as String? ?? '',
    ingredientId: r['ingredient_id'] as String? ?? '',
    ingredientName: r['ingredient_name'] as String? ?? '(nguyên liệu không còn)',
    kind: IngredientKind.fromCode(r['ingredient_kind'] as String?),
    purchaseUnit: r['ingredient_purchase_unit'] as String? ?? '',
    quantity: (r['quantity'] as num?)?.toDouble() ?? 0,
    factor: (r['purchase_factor'] as num?)?.toDouble() ?? 1,
    totalPrice: (r['total_price'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String purchaseId;
  final String ingredientId;
  final String ingredientName;
  final IngredientKind kind;

  /// Đơn vị mua HIỆN TẠI của nguyên liệu (số lượng lưu theo đơn vị mua lúc mua).
  final String purchaseUnit;

  /// Số lượng theo đơn vị mua.
  final double quantity;

  /// Hệ số LÚC MUA (1 đơn vị mua = bao nhiêu đơn vị gốc).
  final double factor;
  final int totalPrice;

  PurchaseLineInput get calcInput => PurchaseLineInput(
    purchaseId: purchaseId,
    ingredientId: ingredientId,
    quantity: quantity,
    factor: factor,
    totalPrice: totalPrice,
  );

  /// Đơn giá thực tế theo đơn vị mua.
  double? get unitPriceValue => unitPrice(totalPrice, quantity);
}

/// Phiếu đi chợ (purchases) + các đợt gắn (purchase_batches) + dòng mua.
class Purchase {
  const Purchase({
    required this.id,
    required this.storeId,
    required this.purchasedAt,
    this.note,
    this.batchIds = const [],
    this.items = const [],
  });

  final String id;
  final String storeId;

  /// Ngày mua (UTC); hiển thị giờ Việt Nam.
  final DateTime purchasedAt;
  final String? note;

  /// Các đợt gắn với phiếu (thứ tự ổn định theo id).
  final List<String> batchIds;
  final List<PurchaseItem> items;

  int get total => items.fold(0, (n, i) => n + i.totalPrice);

  String get purchasedAtText => formatVnDateTime(purchasedAt);

  /// Dòng mua của 1 nguyên liệu (mỗi nguyên liệu 1 dòng / phiếu – mua thêm thì cộng dồn).
  PurchaseItem? itemOf(String ingredientId) {
    for (final i in items) {
      if (i.ingredientId == ingredientId) return i;
    }
    return null;
  }
}
