import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../products/models/product.dart';
import '../models/topping.dart';

/// Topping dùng một nguyên liệu (cho màn chi tiết nguyên liệu).
class ToppingUsingIngredient {
  const ToppingUsingIngredient({required this.id, required this.name, required this.quantity});
  final String id;
  final String name;

  /// Lượng cho 1 phần topping.
  final double quantity;
}

/// Đọc / ghi topping và công thức 1 phần (topping_ingredients) trên database trên máy
/// (PowerSync, chạy được offline).
class ToppingRepository {
  const ToppingRepository();

  static const _table = 'toppings';

  // Truy vấn nhiều bảng: khai báo rõ bảng cần theo dõi để danh sách luôn tự cập nhật
  // (không phụ thuộc PowerSync tự đoán bằng EXPLAIN – có thể sai trên web).
  static const _listTables = ['toppings', 'topping_ingredients'];

  static const _listSql = 'SELECT t.id, t.store_id, t.name, t.price, t.is_active, '
      '(SELECT count(*) FROM topping_ingredients ti WHERE ti.topping_id = t.id) AS recipe_count '
      'FROM toppings t';

  static const _usageSql = 'SELECT count(*) AS n FROM order_item_toppings WHERE topping_id = ?';

  Stream<List<Topping>> watchAll(String storeId) => appDb
      .watch('$_listSql WHERE t.store_id = ?', parameters: [storeId], triggerOnTables: _listTables)
      .map((rows) => rows.map(Topping.fromRow).toList());

  /// Một topping (null nếu đã bị xóa).
  Stream<Topping?> watchOne(String id) => appDb
      .watch('$_listSql WHERE t.id = ?', parameters: [id], triggerOnTables: _listTables)
      .map((rows) => rows.isEmpty ? null : Topping.fromRow(rows.first));

  /// Số dòng topping trong đơn hàng (có thì không cho xóa).
  Stream<int> watchOrderCount(String id) =>
      appDb.watch(_usageSql, parameters: [id]).map((rows) => rows.first['n'] as int? ?? 0);

  /// Các topping dùng một nguyên liệu (cho màn chi tiết nguyên liệu).
  Stream<List<ToppingUsingIngredient>> watchToppingsUsing(String ingredientId) => appDb
      .watch(
        'SELECT t.id, t.name, ti.quantity FROM topping_ingredients ti '
        'JOIN toppings t ON t.id = ti.topping_id WHERE ti.ingredient_id = ?',
        parameters: [ingredientId],
        triggerOnTables: const ['topping_ingredients', 'toppings'],
      )
      .map((rows) => rows
          .map((r) => ToppingUsingIngredient(
                id: r['id'] as String,
                name: r['name'] as String? ?? '',
                quantity: (r['quantity'] as num?)?.toDouble() ?? 0,
              ))
          .toList());

  /// Topping KHÁC trong cùng cửa hàng có tên trùng (tính cả đã ngừng dùng).
  Future<DuplicateName?> findSameName(String storeId, String name, {String? excludeId}) =>
      findDuplicateName(_table, storeId: storeId, name: name, excludeId: excludeId);

  Future<String> insert({required String storeId, required String name, required int price}) async {
    final id = newId();
    await appDb.execute(
      'INSERT INTO toppings (id, store_id, name, price, is_active) VALUES (?, ?, ?, ?, 1)',
      [id, storeId, name, price],
    );
    return id;
  }

  Future<void> update(String id, {required String name, required int price}) =>
      appDb.execute('UPDATE toppings SET name = ?, price = ? WHERE id = ?', [name, price, id]);

  Future<void> setActive(String id, {required bool active}) =>
      setActiveRow(_table, id, active: active);

  /// Xóa topping + công thức của nó, trong 1 transaction. Đã có trong đơn thì KHÔNG
  /// xóa (kiểm tra lại ngay trong transaction vì máy khác có thể vừa thêm đơn).
  Future<void> delete(String id) => appDb.writeTransaction((tx) async {
        final used = (await tx.get(_usageSql, [id]))['n'] as int? ?? 0;
        if (used > 0) {
          throw StateError('Topping đã có trong đơn hàng nên không xóa được.');
        }
        await tx.execute('DELETE FROM topping_ingredients WHERE topping_id = ?', [id]);
        await tx.execute('DELETE FROM toppings WHERE id = ?', [id]);
      });

  // ---------------------------------------------------------------------------
  // Công thức 1 PHẦN (topping_ingredients)
  // ---------------------------------------------------------------------------

  Stream<List<RecipeLine>> watchRecipe(String toppingId) => appDb
      .watch(
        'SELECT ti.id, ti.ingredient_id, ti.quantity, i.name AS ingredient_name, '
        'i.kind, i.base_unit, i.is_active AS ingredient_active '
        'FROM topping_ingredients ti LEFT JOIN ingredients i ON i.id = ti.ingredient_id '
        'WHERE ti.topping_id = ?',
        parameters: [toppingId],
        triggerOnTables: const ['topping_ingredients', 'ingredients'],
      )
      .map((rows) => rows.map(RecipeLine.fromRow).toList());

  Future<String?> findRecipeLine(String toppingId, String ingredientId) async {
    final row = await appDb.getOptional(
      'SELECT id FROM topping_ingredients WHERE topping_id = ? AND ingredient_id = ?',
      [toppingId, ingredientId],
    );
    return row?['id'] as String?;
  }

  Future<void> addRecipeLine({
    required String storeId,
    required String toppingId,
    required String ingredientId,
    required double quantity,
  }) =>
      appDb.execute(
        'INSERT INTO topping_ingredients (id, store_id, topping_id, ingredient_id, quantity) '
        'VALUES (?, ?, ?, ?, ?)',
        [newId(), storeId, toppingId, ingredientId, quantity],
      );

  Future<void> updateRecipeQuantity(String lineId, double quantity) =>
      appDb.execute('UPDATE topping_ingredients SET quantity = ? WHERE id = ?', [quantity, lineId]);

  Future<void> deleteRecipeLine(String lineId) =>
      appDb.execute('DELETE FROM topping_ingredients WHERE id = ?', [lineId]);
}
