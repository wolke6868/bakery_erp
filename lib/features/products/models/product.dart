import '../../../core/calc/recipe_calc.dart';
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

/// Một dòng công thức kèm thông tin nguyên liệu. Dùng cho cả công thức bánh
/// (product_ingredients: định lượng cho 1 CÁI BÁNH) và công thức bán thành phẩm
/// (semi_components: định lượng cho 1 MẺ). Số lượng theo đơn vị gốc.
class RecipeLine {
  const RecipeLine({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.kind,
    required this.baseUnit,
    required this.quantity,
    required this.ingredientActive,
  });

  factory RecipeLine.fromRow(Map<String, dynamic> row) => RecipeLine(
        id: row['id'] as String,
        ingredientId: row['ingredient_id'] as String,
        ingredientName: row['ingredient_name'] as String? ?? '(nguyên liệu đã bị xóa)',
        kind: IngredientKind.fromCode(row['kind'] as String?),
        baseUnit: row['base_unit'] as String? ?? '',
        quantity: (row['quantity'] as num?)?.toDouble() ?? 0,
        ingredientActive: (row['ingredient_active'] as int? ?? 1) != 0,
      );

  final String id;
  final String ingredientId;
  final String ingredientName;
  final IngredientKind kind;
  final String baseUnit;
  final double quantity;
  final bool ingredientActive;
}
