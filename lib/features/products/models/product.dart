import '../../../core/utils/vn_number.dart';

/// Bánh (bảng products), kèm số nguyên liệu trong công thức.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.price,
    this.description,
    this.isActive = true,
    this.recipeCount = 0,
  });

  factory Product.fromRow(Map<String, dynamic> row) => Product(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        price: row['price'] as int? ?? 0,
        description: row['description'] as String?,
        isActive: (row['is_active'] as int? ?? 1) != 0,
        recipeCount: row['recipe_count'] as int? ?? 0,
      );

  final String id;
  final String name;

  /// Giá bán (VND).
  final int price;
  final String? description;
  final bool isActive;

  /// Số nguyên liệu trong công thức.
  final int recipeCount;

  String get priceText => formatVnd(price);
}

/// Một dòng công thức (product_ingredients) kèm thông tin nguyên liệu.
/// [quantity] là định lượng cho 1 CÁI BÁNH, theo đơn vị gốc.
class RecipeLine {
  const RecipeLine({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.baseUnit,
    required this.purchaseUnit,
    required this.purchaseFactor,
    required this.quantity,
    required this.ingredientActive,
  });

  factory RecipeLine.fromRow(Map<String, dynamic> row) => RecipeLine(
        id: row['id'] as String,
        ingredientId: row['ingredient_id'] as String,
        ingredientName: row['ingredient_name'] as String? ?? '(nguyên liệu đã bị xóa)',
        baseUnit: row['base_unit'] as String? ?? '',
        purchaseUnit: row['purchase_unit'] as String? ?? '',
        purchaseFactor: (row['purchase_factor'] as num?)?.toDouble() ?? 1,
        quantity: (row['quantity'] as num?)?.toDouble() ?? 0,
        ingredientActive: (row['ingredient_active'] as int? ?? 1) != 0,
      );

  final String id;
  final String ingredientId;
  final String ingredientName;
  final String baseUnit;
  final String purchaseUnit;
  final double purchaseFactor;
  final double quantity;
  final bool ingredientActive;

  /// "2.550 g ≈ 2,55 kg" cho [count] cái bánh. Cùng đơn vị (hệ số 1) thì bỏ phần ≈.
  String totalFor(int count) {
    final total = quantity * count;
    final base = '${formatVnNumber(total)} $baseUnit';
    if (purchaseFactor <= 0 || purchaseFactor == 1 || purchaseUnit.trim().isEmpty) return base;
    return '$base ≈ ${formatVnNumber(total / purchaseFactor)} $purchaseUnit';
  }
}
