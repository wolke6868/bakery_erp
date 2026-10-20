import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/catalog/catalog_list.dart';
import '../../stores/data/store_session.dart';
import '../data/topping_repository.dart';
import '../models/topping.dart';

/// Danh mục Topping (Menu & Cài đặt → Danh mục → Topping). Theo mẫu chuẩn màn danh mục.
class ToppingsScreen extends StatefulWidget {
  const ToppingsScreen({super.key, required this.session});

  final StoreSession session;

  @override
  State<ToppingsScreen> createState() => _ToppingsScreenState();
}

class _ToppingsScreenState extends State<ToppingsScreen> {
  static const _repo = ToppingRepository();

  String? _storeId;
  Stream<List<Topping>>? _stream;

  Stream<List<Topping>> _streamFor(String storeId) {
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
      appBar: AppBar(title: const Text('Topping')),
      body: store == null
          ? const SizedBox.shrink()
          : CatalogList<Topping>(
              stream: _streamFor(store.storeId),
              nameOf: (t) => t.name,
              isActiveOf: (t) => t.isActive,
              searchTextsOf: (t) => [t.name],
              entityLabel: 'topping',
              searchHint: 'Tìm topping',
              emptyIcon: Icons.add_circle_outline,
              onAdd: () => context.push('/settings/toppings/new'),
              itemBuilder: (context, t) => CatalogTile(
                name: t.name,
                isActive: t.isActive,
                leadingIcon: Icons.add_circle_outline,
                // Không có công thức là bình thường (chỉ cộng tiền) → ghi chú xám, không cảnh báo.
                subtitle: t.recipeCount > 0
                    ? '${t.priceText} · ${t.recipeCount} nguyên liệu'
                    : '${t.priceText} · Chỉ cộng tiền',
                onTap: () => context.push('/settings/toppings/${t.id}'),
              ),
            ),
    );
  }
}
