import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../products/data/product_repository.dart';
import '../../products/widgets/recipe_section.dart';
import '../../toppings/data/topping_repository.dart';
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';
import '../widgets/kind_selector.dart';
import '../widgets/semi_recipe_editor.dart';

/// Chi tiết nguyên liệu / vật tư / bán thành phẩm: thông tin, (bán thành phẩm)
/// công thức 1 mẻ + thử tính theo mẻ, nơi đang dùng, Ngừng dùng / Dùng lại,
/// Xóa (chỉ khi chưa được dùng ở đâu).
class IngredientDetailScreen extends StatelessWidget {
  const IngredientDetailScreen({super.key, required this.ingredientId});

  final String ingredientId;

  static const _repo = IngredientRepository();

  Future<void> _toggleActive(BuildContext context, Ingredient item) async {
    await _repo.setActive(item.id, active: !item.isActive);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(item.isActive ? 'Đã ngừng dùng "${item.name}"' : 'Đã dùng lại "${item.name}"'),
        ),
      );
    }
  }

  Future<void> _delete(BuildContext context, Ingredient item) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Xóa ${item.kind.label.toLowerCase()} "${item.name}"?',
      message: item.isSemi
          ? 'Bán thành phẩm và công thức mẻ của nó sẽ bị xóa hẳn, không khôi phục được.'
          : 'Nguyên liệu sẽ bị xóa hẳn và không khôi phục được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await _repo.delete(item.id);
    } on StateError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã xóa "${item.name}"')));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repo.watchOne(ingredientId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final item = snapshot.data;
        if (item == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.egg_outlined,
              message: 'Không tìm thấy nguyên liệu này (có thể đã bị xóa).',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(item.kind.label),
            actions: [
              IconButton(
                tooltip: 'Sửa',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/settings/ingredients/${item.id}/edit'),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _buildBody(context, item),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, Ingredient item) {
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: _repo.watchUsage(item.id),
      builder: (context, snapshot) {
        final usage = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(item.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: [KindChip(item.kind), if (!item.isActive) const InactiveChip()]),
            const SizedBox(height: 8),
            InfoRow(icon: kindIcon(item.kind), label: 'Loại', value: kindDescription(item.kind)),
            InfoRow(icon: Icons.straighten, label: 'Đơn vị gốc (dùng trong công thức)', value: item.baseUnit),
            if (item.isSemi)
              InfoRow(icon: Icons.soup_kitchen_outlined, label: 'Mỗi mẻ', value: item.batchYieldText)
            else ...[
              InfoRow(
                icon: Icons.shopping_basket,
                label: 'Đơn vị mua (khi đi chợ)',
                value: item.purchaseUnit,
              ),
              InfoRow(icon: Icons.swap_horiz, label: 'Quy đổi', value: item.conversionText),
            ],
            if (item.isSemi) ...[
              const SectionTitle('Công thức 1 mẻ'),
              RecipeSection(
                key: ValueKey(item.id),
                editor: SemiRecipeEditor(storeId: item.storeId, semi: item),
              ),
            ],
            const SectionTitle('Dùng trong'),
            _UsedIn(item: item),
            const SizedBox(height: 32),
            ActiveDeleteSection(
              isActive: item.isActive,
              usageCount: usage?.blockingDelete,
              inUseHint:
                  'Đang dùng trong ${usage?.recipes ?? 0} công thức bánh/topping, '
                  '${usage?.semiParents ?? 0} công thức bán thành phẩm và '
                  '${usage?.purchases ?? 0} dòng phiếu đi chợ nên không xóa được. '
                  'Hãy chọn "Ngừng dùng" để ẩn khỏi danh sách.',
              onToggleActive: () => _toggleActive(context, item),
              onDelete: () => _delete(context, item),
            ),
          ],
        );
      },
    );
  }
}

/// Các bánh và bán thành phẩm có nguyên liệu này trong công thức (bấm để mở).
class _UsedIn extends StatelessWidget {
  const _UsedIn({required this.item});

  final Ingredient item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: const ProductRepository().watchProductsUsing(item.id),
      builder: (context, productSnap) => StreamBuilder(
        stream: const IngredientRepository().watchSemisUsing(item.id),
        builder: (context, semiSnap) => StreamBuilder(
          stream: const ToppingRepository().watchToppingsUsing(item.id),
          builder: (context, toppingSnap) {
            final products = productSnap.data;
            final semis = semiSnap.data;
            final toppings = toppingSnap.data;
            if (products == null || semis == null || toppings == null) return const SizedBox.shrink();
            if (products.isEmpty && semis.isEmpty && toppings.isEmpty) {
              return Text(
                'Chưa có bánh, topping hay bán thành phẩm nào dùng nguyên liệu này.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              );
            }
            products.sort((a, b) => compareVietnamese(a.name, b.name));
            semis.sort((a, b) => compareVietnamese(a.name, b.name));
            toppings.sort((a, b) => compareVietnamese(a.name, b.name));
            return Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final p in products)
                    ListTile(
                      leading: const Icon(Icons.cake),
                      title: Text(p.name),
                      subtitle: Text('Bánh · ${formatVnNumber(p.quantity)} ${item.baseUnit} cho 1 bánh'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/settings/products/${p.id}'),
                    ),
                  for (final s in semis)
                    ListTile(
                      leading: const Icon(Icons.soup_kitchen_outlined),
                      title: Text(s.name),
                      subtitle: Text(
                        'Bán thành phẩm · ${formatVnNumber(s.quantity)} ${item.baseUnit} cho 1 mẻ',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/settings/ingredients/${s.id}'),
                    ),
                  for (final t in toppings)
                    ListTile(
                      leading: const Icon(Icons.add_circle_outline),
                      title: Text(t.name),
                      subtitle: Text('Topping · ${formatVnNumber(t.quantity)} ${item.baseUnit} cho 1 phần'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/settings/toppings/${t.id}'),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
