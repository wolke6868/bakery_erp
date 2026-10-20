import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../products/data/product_repository.dart';
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';

/// Chi tiết nguyên liệu: đơn vị, quy đổi, nơi đang dùng (bước 2.3),
/// Ngừng dùng / Dùng lại, Xóa (chỉ khi chưa có trong công thức / phiếu đi chợ).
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
      title: 'Xóa nguyên liệu "${item.name}"?',
      message: 'Nguyên liệu sẽ bị xóa hẳn và không khôi phục được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!confirmed) return;
    await _repo.delete(item.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa nguyên liệu "${item.name}"')),
      );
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
            title: const Text('Nguyên liệu'),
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
            Text(
              item.name,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (!item.isActive) ...[
              const SizedBox(height: 4),
              const Align(alignment: Alignment.centerLeft, child: InactiveChip()),
            ],
            const SizedBox(height: 8),
            InfoRow(icon: Icons.straighten, label: 'Đơn vị gốc (dùng trong công thức)', value: item.baseUnit),
            InfoRow(icon: Icons.shopping_basket, label: 'Đơn vị mua (khi đi chợ)', value: item.purchaseUnit),
            InfoRow(icon: Icons.swap_horiz, label: 'Quy đổi', value: item.conversionText),
            const SectionTitle('Dùng trong các bánh'),
            _ProductsUsing(item: item),
            const SizedBox(height: 32),
            ActiveDeleteSection(
              isActive: item.isActive,
              usageCount: usage?.total,
              inUseHint: 'Nguyên liệu đang dùng trong ${usage?.recipes ?? 0} công thức và '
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

/// Danh sách bánh có nguyên liệu này trong công thức (bấm để mở bánh).
class _ProductsUsing extends StatelessWidget {
  const _ProductsUsing({required this.item});

  final Ingredient item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: const ProductRepository().watchProductsUsing(item.id),
      builder: (context, snapshot) {
        final products = snapshot.data;
        if (products == null) return const SizedBox.shrink();
        if (products.isEmpty) {
          return Text(
            'Chưa có bánh nào dùng nguyên liệu này.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          );
        }
        products.sort((a, b) => compareVietnamese(a.name, b.name));
        return Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final p in products)
                ListTile(
                  leading: const Icon(Icons.cake),
                  title: Text(p.name),
                  subtitle: Text('${formatVnNumber(p.quantity)} ${item.baseUnit} cho 1 bánh'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/settings/products/${p.id}'),
                ),
            ],
          ),
        );
      },
    );
  }
}
