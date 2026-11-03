import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../calc/recipe_calc.dart';
import 'app_database.dart';

/// Nạp dữ liệu công thức của 1 cửa hàng cho bộ tính (lib/core/calc). [db]: chỉ truyền khi test.
Future<CalcData> loadCalcData(String storeId, {PowerSyncDatabase? db}) async {
  final database = db ?? appDb;
  final ingredientRows = await database.getAll(
    'SELECT id, name, kind, base_unit, purchase_unit, purchase_factor, batch_yield, is_pinned '
    'FROM ingredients WHERE store_id = ?',
    [storeId],
  );
  final productRows = await database.getAll(
    'SELECT product_id, ingredient_id, quantity FROM product_ingredients WHERE store_id = ?',
    [storeId],
  );
  final toppingRows = await database.getAll(
    'SELECT topping_id, ingredient_id, quantity FROM topping_ingredients WHERE store_id = ?',
    [storeId],
  );
  final semiRows = await database.getAll(
    'SELECT semi_id, component_id, quantity FROM semi_components WHERE store_id = ?',
    [storeId],
  );

  final productRecipes = <String, List<CalcComponent>>{};
  for (final r in productRows) {
    productRecipes.putIfAbsent(r['product_id'] as String, () => []).add(
          CalcComponent(r['ingredient_id'] as String, (r['quantity'] as num?)?.toDouble() ?? 0),
        );
  }
  final toppingRecipes = <String, List<CalcComponent>>{};
  for (final r in toppingRows) {
    toppingRecipes.putIfAbsent(r['topping_id'] as String, () => []).add(
          CalcComponent(r['ingredient_id'] as String, (r['quantity'] as num?)?.toDouble() ?? 0),
        );
  }
  final semiRecipes = <String, List<CalcComponent>>{};
  for (final r in semiRows) {
    semiRecipes.putIfAbsent(r['semi_id'] as String, () => []).add(
          CalcComponent(r['component_id'] as String, (r['quantity'] as num?)?.toDouble() ?? 0),
        );
  }

  return CalcData(
    ingredients: {
      for (final r in ingredientRows)
        r['id'] as String: CalcIngredient(
          id: r['id'] as String,
          name: r['name'] as String? ?? '',
          kind: IngredientKind.fromCode(r['kind'] as String?),
          baseUnit: r['base_unit'] as String? ?? '',
          purchaseUnit: r['purchase_unit'] as String?,
          purchaseFactor: (r['purchase_factor'] as num?)?.toDouble(),
          batchYield: (r['batch_yield'] as num?)?.toDouble(),
          isPinned: (r['is_pinned'] as int? ?? 0) != 0,
        ),
    },
    productRecipes: productRecipes,
    semiRecipes: semiRecipes,
    toppingRecipes: toppingRecipes,
  );
}

/// Như [loadCalcData] nhưng tự nạp lại mỗi khi nguyên liệu / công thức đổi.
Stream<CalcData> watchCalcData(String storeId) => appDb
    .onChange(const ['ingredients', 'product_ingredients', 'semi_components', 'topping_ingredients'])
    .asyncMap((_) => loadCalcData(storeId));
