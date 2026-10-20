import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/catalog/catalog_list.dart';
import '../../stores/data/store_session.dart';
import '../data/product_repository.dart';
import '../models/product.dart';

/// Danh mục Bánh (Menu & Cài đặt → Danh mục → Bánh). Theo mẫu chuẩn màn danh mục.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, required this.session});

  final StoreSession session;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const _repo = ProductRepository();

  String? _storeId;
  Stream<List<Product>>? _stream;

  Stream<List<Product>> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchAll(storeId);
    }
    return _stream!;
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Bánh')),
      body: store == null
          ? const SizedBox.shrink()
          : CatalogList<Product>(
              stream: _streamFor(store.storeId),
              nameOf: (p) => p.name,
              isActiveOf: (p) => p.isActive,
              searchTextsOf: (p) => [p.name],
              entityLabel: 'bánh',
              searchHint: 'Tìm bánh',
              emptyIcon: Icons.cake_outlined,
              onAdd: () => context.push('/settings/products/new'),
              itemBuilder: (context, p) => CatalogTile(
                name: p.name,
                isActive: p.isActive,
                leadingIcon: Icons.cake,
                subtitle: p.recipeCount > 0
                    ? '${p.priceText} · ${p.recipeCount} nguyên liệu'
                    : p.priceText,
                badges: [if (p.recipeCount == 0) const WarningChip('Chưa có công thức')],
                onTap: () => context.push('/settings/products/${p.id}'),
              ),
            ),
    );
  }
}
