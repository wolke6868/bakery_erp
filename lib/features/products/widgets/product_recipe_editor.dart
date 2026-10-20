import 'package:flutter/material.dart';

import '../../../core/calc/recipe_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../data/product_repository.dart';
import '../models/product.dart';
import 'recipe_editor.dart';

/// Công thức BÁNH: định lượng cho 1 cái bánh; chọn được cả 3 loại nguyên liệu.
class ProductRecipeEditor extends RecipeEditor {
  ProductRecipeEditor({required this.storeId, required this.product});

  @override
  final String storeId;
  final Product product;

  static const _repo = ProductRepository();

  @override
  Set<IngredientKind> get pickableKinds => IngredientKind.values.toSet();

  @override
  String get perLabel => 'cho 1 cái bánh';

  @override
  String get intro => 'Định lượng cho 1 cái bánh (theo đơn vị gốc). App tự nhân theo số bánh '
      'và tự bung bán thành phẩm ra nguyên liệu khi tính.';

  @override
  String get calcUnit => 'bánh';

  @override
  Stream<List<RecipeLine>> watchLines() => _repo.watchRecipe(product.id);

  @override
  Future<String?> findLine(String ingredientId) => _repo.findRecipeLine(product.id, ingredientId);

  @override
  Future<void> addLine(String ingredientId, double quantity) => _repo.addRecipeLine(
        storeId: storeId,
        productId: product.id,
        ingredientId: ingredientId,
        quantity: quantity,
      );

  @override
  Future<void> updateQuantity(String lineId, double quantity) =>
      _repo.updateRecipeQuantity(lineId, quantity);

  @override
  Future<void> deleteLine(String lineId) => _repo.deleteRecipeLine(lineId);

  @override
  CalcResult calculate(CalcData data, int count) =>
      calculateRequirements(data, products: {product.id: count});

  @override
  String get copyLabel => 'Sao chép công thức từ bánh khác';

  @override
  Future<void> copyFromOther(BuildContext context, List<RecipeLine> lines) async {
    final rows = await appDb.getAll(
      'SELECT p.id, p.name, p.price, p.is_active, '
      '(SELECT count(*) FROM product_ingredients pi WHERE pi.product_id = p.id) AS recipe_count '
      'FROM products p WHERE p.store_id = ? AND p.id != ?',
      [storeId, product.id],
    );
    final others = rows.map(Product.fromRow).where((p) => p.recipeCount > 0).toList();
    if (!context.mounted) return;

    final picked = await showPickerSheet<Product>(
      context,
      title: 'Sao chép công thức từ bánh',
      items: others,
      nameOf: (p) => p.name,
      subtitleOf: (p) => '${p.recipeCount} nguyên liệu',
      searchHint: 'Tìm bánh (không cần dấu)',
      emptyText: 'Chưa có bánh nào khác có công thức.',
    );
    final source = picked?.item;
    if (source == null || !context.mounted) return;

    if (lines.isNotEmpty) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Thay công thức hiện tại?',
        message: 'Công thức của "${product.name}" (${lines.length} nguyên liệu) sẽ bị thay '
            'bằng công thức của "${source.name}" (${source.recipeCount} nguyên liệu).',
        confirmLabel: 'Thay',
        destructive: true,
      );
      if (!confirmed) return;
    }
    await _repo.copyRecipe(storeId: storeId, fromProductId: source.id, toProductId: product.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã sao chép công thức từ "${source.name}"')),
      );
    }
  }
}
