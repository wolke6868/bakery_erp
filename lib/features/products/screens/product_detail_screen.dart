import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../stores/data/store_session.dart';
import '../data/product_repository.dart';
import '../models/product.dart';
import '../widgets/product_recipe_editor.dart';
import '../widgets/recipe_section.dart';
import '../widgets/unit_cost_line.dart';

/// Chi tiết bánh: giá, mô tả, "Công thức cho 1 bánh" (thêm / sửa / sao chép / thử tính),
/// Ngừng dùng / Dùng lại, Xóa (chỉ khi chưa có trong đơn nào).
class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.session, required this.productId});

  final StoreSession session;
  final String productId;

  static const _repo = ProductRepository();

  Future<void> _toggleActive(BuildContext context, Product product) async {
    await _repo.setActive(product.id, active: !product.isActive);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            product.isActive ? 'Đã ngừng dùng "${product.name}"' : 'Đã dùng lại "${product.name}"',
          ),
        ),
      );
    }
  }

  Future<void> _delete(BuildContext context, Product product) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Xóa bánh "${product.name}"?',
      message: 'Bánh và công thức của bánh (${product.recipeCount} nguyên liệu) sẽ bị xóa hẳn, '
          'không khôi phục được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await _repo.delete(product.id);
    } on StateError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa bánh "${product.name}"')),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repo.watchOne(productId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final product = snapshot.data;
        final storeId = session.current?.storeId;
        if (product == null || storeId == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.cake_outlined,
              message: 'Không tìm thấy bánh này (có thể đã bị xóa).',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('Bánh'),
            actions: [
              IconButton(
                tooltip: 'Sửa',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/settings/products/${product.id}/edit'),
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
                    child: _buildBody(context, storeId, product),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, String storeId, Product product) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          product.name,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (!product.isActive) ...[
          const SizedBox(height: 4),
          const Align(alignment: Alignment.centerLeft, child: InactiveChip()),
        ],
        const SizedBox(height: 8),
        InfoRow(icon: Icons.sell, label: 'Giá bán', value: product.priceText),
        UnitCostLine(
          key: ValueKey('cost_${product.id}'),
          storeId: storeId,
          productId: product.id,
          price: product.price,
        ),
        InfoRow(icon: Icons.notes, label: 'Mô tả', value: product.description),
        const SectionTitle('Công thức cho 1 bánh'),
        RecipeSection(
          key: ValueKey(product.id),
          editor: ProductRecipeEditor(storeId: storeId, product: product),
        ),
        const SizedBox(height: 32),
        StreamBuilder(
          stream: _repo.watchUsage(product.id),
          builder: (context, snapshot) {
            final usage = snapshot.data;
            return ActiveDeleteSection(
              isActive: product.isActive,
              usageCount: usage?.total,
              inUseHint: 'Bánh đã có trong ${usage?.orderLines ?? 0} dòng đơn hàng'
                  '${(usage?.cookingLines ?? 0) > 0 ? ' và ${usage!.cookingLines} lượt nấu' : ''} '
                  'nên không xóa được. Hãy chọn "Ngừng dùng" để ẩn khỏi danh sách.',
              onToggleActive: () => _toggleActive(context, product),
              onDelete: () => _delete(context, product),
            );
          },
        ),
      ],
    );
  }
}
