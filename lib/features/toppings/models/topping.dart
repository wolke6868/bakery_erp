import '../../../core/utils/vn_number.dart';

/// Topping (bảng toppings), kèm số nguyên liệu trong công thức 1 phần.
/// Topping dùng được cho MỌI loại bánh. Không có công thức = chỉ cộng tiền.
class Topping {
  const Topping({
    required this.id,
    required this.name,
    required this.price,
    this.storeId = '',
    this.isActive = true,
    this.recipeCount = 0,
  });

  factory Topping.fromRow(Map<String, dynamic> row) => Topping(
        id: row['id'] as String,
        storeId: row['store_id'] as String? ?? '',
        name: row['name'] as String? ?? '',
        price: row['price'] as int? ?? 0,
        isActive: (row['is_active'] as int? ?? 1) != 0,
        recipeCount: row['recipe_count'] as int? ?? 0,
      );

  final String id;
  final String storeId;
  final String name;

  /// Giá cộng thêm cho 1 phần (VND).
  final int price;
  final bool isActive;

  /// Số nguyên liệu trong công thức 1 phần (0 = chỉ cộng tiền).
  final int recipeCount;

  /// "+ 10.000 đ".
  String get priceText => '+ ${formatVnd(price)}';
}
