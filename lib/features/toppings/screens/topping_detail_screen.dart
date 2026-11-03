import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../products/widgets/unit_cost_line.dart';
import '../../products/widgets/recipe_section.dart';
import '../data/topping_repository.dart';
import '../models/topping.dart';
import '../widgets/topping_recipe_editor.dart';

/// Chi tiết topping: giá cộng thêm, "Công thức cho 1 phần" + Thử tính theo số phần,
/// Ngừng dùng / Dùng lại, Xóa (chỉ khi chưa có trong đơn nào).
class ToppingDetailScreen extends StatelessWidget {
  const ToppingDetailScreen({super.key, required this.toppingId});

  final String toppingId;

  static const _repo = ToppingRepository();

  Future<void> _toggleActive(BuildContext context, Topping topping) async {
    await _repo.setActive(topping.id, active: !topping.isActive);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            topping.isActive ? 'Đã ngừng dùng "${topping.name}"' : 'Đã dùng lại "${topping.name}"',
          ),
        ),
      );
    }
  }

  Future<void> _delete(BuildContext context, Topping topping) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Xóa topping "${topping.name}"?',
      message: topping.recipeCount > 0
          ? 'Topping và công thức của nó (${topping.recipeCount} nguyên liệu) sẽ bị xóa hẳn, '
              'không khôi phục được.'
          : 'Topping sẽ bị xóa hẳn, không khôi phục được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await _repo.delete(topping.id);
    } on StateError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa topping "${topping.name}"')),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repo.watchOne(toppingId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final topping = snapshot.data;
        if (topping == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.add_circle_outline,
              message: 'Không tìm thấy topping này (có thể đã bị xóa).',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('Topping'),
            actions: [
              IconButton(
                tooltip: 'Sửa',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/settings/toppings/${topping.id}/edit'),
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
                    child: _buildBody(context, topping),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, Topping topping) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.add_circle_outline, color: theme.colorScheme.primary, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                topping.name,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (!topping.isActive) ...[
          const SizedBox(height: 4),
          const Align(alignment: Alignment.centerLeft, child: InactiveChip()),
        ],
        const SizedBox(height: 8),
        InfoRow(icon: Icons.sell, label: 'Giá cộng thêm (cho 1 phần)', value: topping.priceText),
        UnitCostLine(
          key: ValueKey('cost_${topping.id}'),
          storeId: topping.storeId,
          toppingId: topping.id,
          price: topping.price,
        ),
        InfoRow(
          icon: Icons.cake_outlined,
          label: 'Dùng cho',
          value: 'Mọi loại bánh',
        ),
        const SectionTitle('Công thức cho 1 phần'),
        RecipeSection(
          key: ValueKey(topping.id),
          editor: ToppingRecipeEditor(storeId: topping.storeId, topping: topping),
        ),
        const SizedBox(height: 32),
        StreamBuilder(
          stream: _repo.watchOrderCount(topping.id),
          builder: (context, snapshot) {
            final orders = snapshot.data;
            return ActiveDeleteSection(
              isActive: topping.isActive,
              usageCount: orders,
              inUseHint: 'Topping đã có trong ${orders ?? 0} dòng đơn hàng nên không xóa được. '
                  'Hãy chọn "Ngừng dùng" để ẩn khỏi danh sách.',
              onToggleActive: () => _toggleActive(context, topping),
              onDelete: () => _delete(context, topping),
            );
          },
        ),
      ],
    );
  }
}
