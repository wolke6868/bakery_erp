import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_list.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../../ingredients/models/ingredient.dart';
import '../data/product_repository.dart';
import '../models/product.dart';
import 'recipe_calculator.dart';
import 'recipe_quantity_dialog.dart';

/// Mục "Công thức cho 1 bánh" trong chi tiết bánh: danh sách dòng (bấm để sửa / xóa),
/// Thêm nguyên liệu, Sao chép công thức từ bánh khác, khung Thử tính.
class RecipeSection extends StatelessWidget {
  const RecipeSection({super.key, required this.storeId, required this.product});

  final String storeId;
  final Product product;

  static const _repo = ProductRepository();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repo.watchRecipe(product.id),
      builder: (context, snapshot) {
        final lines = snapshot.data;
        if (lines == null) return const Center(child: CircularProgressIndicator());
        lines.sort((a, b) => compareVietnamese(a.ingredientName, b.ingredientName));
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Định lượng nguyên liệu cho 1 cái bánh (theo đơn vị gốc). '
              'App tự nhân theo số bánh khi tính.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (lines.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: WarningChip('Chưa có công thức'),
              ),
            for (final line in lines)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(line.ingredientName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: line.ingredientActive
                      ? null
                      : const Align(
                          alignment: Alignment.centerLeft,
                          child: WarningChip('Nguyên liệu đã ngừng dùng'),
                        ),
                  trailing: Text(
                    '${formatVnNumber(line.quantity)} ${line.baseUnit}',
                    style: theme.textTheme.titleMedium,
                  ),
                  onTap: () => _editLine(context, line),
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _addIngredient(context, lines),
                icon: const Icon(Icons.add),
                label: const Text('Thêm nguyên liệu'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _copyFromOther(context, lines),
                icon: const Icon(Icons.copy_all),
                label: const Text('Sao chép công thức từ bánh khác'),
              ),
            ),
            const SizedBox(height: 16),
            RecipeCalculator(lines: lines),
          ],
        );
      },
    );
  }

  Future<void> _editLine(BuildContext context, RecipeLine line) async {
    final result = await showRecipeQuantityDialog(
      context,
      ingredientName: line.ingredientName,
      baseUnit: line.baseUnit,
      initial: line.quantity,
    );
    if (result == null) return;
    if (result.delete) {
      await _repo.deleteRecipeLine(line.id);
    } else {
      await _repo.updateRecipeQuantity(line.id, result.quantity!);
    }
  }

  Future<void> _addIngredient(BuildContext context, List<RecipeLine> lines) async {
    final rows = await appDb.getAll(
      'SELECT * FROM ingredients WHERE store_id = ? AND is_active = 1',
      [storeId],
    );
    final ingredients = rows.map(Ingredient.fromRow).toList();
    final inRecipe = {for (final l in lines) l.ingredientId};
    if (!context.mounted) return;

    final picked = await showPickerSheet<Ingredient>(
      context,
      title: 'Chọn nguyên liệu',
      items: ingredients,
      nameOf: (i) => i.name,
      subtitleOf: (i) => 'dùng theo ${i.baseUnit}',
      trailingOf: (i) => inRecipe.contains(i.id) ? const Text('Đã có') : null,
      searchHint: 'Tìm nguyên liệu (không cần dấu)',
      emptyText: 'Không tìm thấy nguyên liệu đang dùng.',
      createLabel: 'Tạo nguyên liệu mới',
    );
    if (picked == null || !context.mounted) return;

    Ingredient? ingredient = picked.item;
    if (picked.createName != null) {
      // Tạo nguyên liệu mới, xong quay lại và chọn sẵn nguyên liệu vừa tạo.
      final newId = await context.push<String>('/settings/ingredients/new', extra: picked.createName);
      if (newId == null) return;
      final row = await appDb.getOptional('SELECT * FROM ingredients WHERE id = ?', [newId]);
      if (row == null) return;
      ingredient = Ingredient.fromRow(row);
    }
    if (ingredient == null || !context.mounted) return;

    // Đã có trong công thức → mở dòng đó để sửa thay vì thêm trùng.
    final existing = lines.where((l) => l.ingredientId == ingredient!.id).firstOrNull;
    if (existing != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${ingredient.name}" đã có trong công thức – sửa số lượng.')),
      );
      await _editLine(context, existing);
      return;
    }

    final result = await showRecipeQuantityDialog(
      context,
      ingredientName: ingredient.name,
      baseUnit: ingredient.baseUnit,
    );
    if (result?.quantity == null) return;
    // Kiểm tra lại lần cuối (máy khác có thể vừa thêm).
    final lineId = await _repo.findRecipeLine(product.id, ingredient.id);
    if (lineId != null) {
      await _repo.updateRecipeQuantity(lineId, result!.quantity!);
    } else {
      await _repo.addRecipeLine(
        storeId: storeId,
        productId: product.id,
        ingredientId: ingredient.id,
        quantity: result!.quantity!,
      );
    }
  }

  Future<void> _copyFromOther(BuildContext context, List<RecipeLine> lines) async {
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
