import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/catalog/catalog_list.dart';
import '../../products/widgets/recipe_section.dart';
import '../../stores/data/store_session.dart';
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';
import '../widgets/kind_selector.dart';

/// Danh mục Nguyên liệu (Menu & Cài đặt → Danh mục → Nguyên liệu).
/// Theo mẫu chuẩn màn danh mục (CLAUDE.md 3.3).
class IngredientsScreen extends StatefulWidget {
  const IngredientsScreen({super.key, required this.session});

  final StoreSession session;

  @override
  State<IngredientsScreen> createState() => _IngredientsScreenState();
}

class _IngredientsScreenState extends State<IngredientsScreen> {
  static const _repo = IngredientRepository();

  String? _storeId;
  Stream<List<Ingredient>>? _stream;

  Stream<List<Ingredient>> _streamFor(String storeId) {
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
      appBar: AppBar(title: const Text('Nguyên liệu')),
      body: store == null
          ? const SizedBox.shrink()
          : CatalogList<Ingredient>(
              stream: _streamFor(store.storeId),
              nameOf: (i) => i.name,
              isActiveOf: (i) => i.isActive,
              searchTextsOf: (i) => [i.name],
              entityLabel: 'nguyên liệu',
              searchHint: 'Tìm nguyên liệu, vật tư, bán thành phẩm',
              emptyIcon: Icons.egg_outlined,
              onAdd: () => context.push('/settings/ingredients/new'),
              filters: [
                for (final kind in IngredientKind.values)
                  CatalogFilter<Ingredient>(kind.label, (i) => i.kind == kind),
              ],
              itemBuilder: (context, i) => CatalogTile(
                name: i.name,
                isActive: i.isActive,
                leadingIcon: kindIcon(i.kind),
                subtitle: i.unitSummary,
                badges: [
                  if (i.isPinned)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.push_pin, size: 14),
                        SizedBox(width: 2),
                        Text('Nguyên liệu chính', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  KindChip(i.kind),
                  if (i.isSemi && i.semiComponentCount == 0) const WarningChip('Chưa có công thức'),
                ],
                onTap: () => context.push('/settings/ingredients/${i.id}'),
              ),
            ),
    );
  }
}
