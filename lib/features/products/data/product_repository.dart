import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../models/product.dart';

/// Bánh đang được dùng ở đâu (có thì không cho xóa).
class ProductUsage {
  const ProductUsage({required this.orderLines, required this.cookingLines});

  /// Số dòng bánh trong đơn hàng.
  final int orderLines;

  /// Số dòng trong lượt nấu.
  final int cookingLines;

  int get total => orderLines + cookingLines;
}

/// Bánh đang dùng một nguyên liệu (cho màn chi tiết nguyên liệu).
class ProductUsingIngredient {
  const ProductUsingIngredient({required this.id, required this.name, required this.quantity});
  final String id;
  final String name;
  final double quantity;
}

/// Đọc / ghi bánh và công thức trên database trên máy (PowerSync, chạy được offline).
/// Công thức = định lượng nguyên liệu cho 1 CÁI BÁNH, theo đơn vị gốc.
class ProductRepository {
  const ProductRepository();

  static const _table = 'products';

  static const _usageSql =
      'SELECT (SELECT count(*) FROM order_items WHERE product_id = ?) AS order_lines, '
      '(SELECT count(*) FROM cooking_round_items WHERE product_id = ?) AS cooking_lines';

  /// Tất cả bánh của cửa hàng, kèm số nguyên liệu trong công thức.
  Stream<List<Product>> watchAll(String storeId) => appDb
      .watch(
        'SELECT p.id, p.name, p.price, p.description, p.is_active, '
        '(SELECT count(*) FROM product_ingredients pi WHERE pi.product_id = p.id) AS recipe_count '
        'FROM products p WHERE p.store_id = ?',
        parameters: [storeId],
        triggerOnTables: const ['products', 'product_ingredients'],
      )
      .map((rows) => rows.map(Product.fromRow).toList());

  /// Một bánh (null nếu đã bị xóa).
  Stream<Product?> watchOne(String id) => appDb
      .watch(
        'SELECT p.*, (SELECT count(*) FROM product_ingredients pi WHERE pi.product_id = p.id) '
        'AS recipe_count FROM products p WHERE p.id = ?',
        parameters: [id],
        triggerOnTables: const ['products', 'product_ingredients'],
      )
      .map((rows) => rows.isEmpty ? null : Product.fromRow(rows.first));

  /// Công thức của bánh (kèm tên, đơn vị, trạng thái nguyên liệu).
  Stream<List<RecipeLine>> watchRecipe(String productId) => appDb
      .watch(
        'SELECT pi.id, pi.ingredient_id, pi.quantity, i.name AS ingredient_name, '
        'i.kind, i.base_unit, i.is_active AS ingredient_active '
        'FROM product_ingredients pi LEFT JOIN ingredients i ON i.id = pi.ingredient_id '
        'WHERE pi.product_id = ?',
        parameters: [productId],
        triggerOnTables: const ['product_ingredients', 'ingredients'],
      )
      .map((rows) => rows.map(RecipeLine.fromRow).toList());

  Stream<ProductUsage> watchUsage(String id) => appDb
      .watch(_usageSql, parameters: [id, id], triggerOnTables: const ['order_items', 'cooking_round_items'])
      .map((rows) => ProductUsage(
            orderLines: rows.first['order_lines'] as int? ?? 0,
            cookingLines: rows.first['cooking_lines'] as int? ?? 0,
          ));

  /// Các bánh dùng một nguyên liệu (cho màn chi tiết nguyên liệu).
  Stream<List<ProductUsingIngredient>> watchProductsUsing(String ingredientId) => appDb
      .watch(
        'SELECT p.id, p.name, pi.quantity FROM product_ingredients pi '
        'JOIN products p ON p.id = pi.product_id WHERE pi.ingredient_id = ?',
        parameters: [ingredientId],
        triggerOnTables: const ['product_ingredients', 'products'],
      )
      .map((rows) => rows
          .map((r) => ProductUsingIngredient(
                id: r['id'] as String,
                name: r['name'] as String? ?? '',
                quantity: (r['quantity'] as num?)?.toDouble() ?? 0,
              ))
          .toList());

  /// Bánh KHÁC trong cùng cửa hàng có tên trùng (tính cả đã ngừng dùng).
  Future<DuplicateName?> findSameName(String storeId, String name, {String? excludeId}) =>
      findDuplicateName(_table, storeId: storeId, name: name, excludeId: excludeId);

  Future<String> insert({
    required String storeId,
    required String name,
    required int price,
    String? description,
  }) async {
    final id = newId();
    await appDb.execute(
      'INSERT INTO products (id, store_id, name, price, description, is_active) '
      'VALUES (?, ?, ?, ?, ?, 1)',
      [id, storeId, name, price, _nullIfEmpty(description)],
    );
    return id;
  }

  Future<void> update(String id, {required String name, required int price, String? description}) =>
      appDb.execute(
        'UPDATE products SET name = ?, price = ?, description = ? WHERE id = ?',
        [name, price, _nullIfEmpty(description), id],
      );

  Future<void> setActive(String id, {required bool active}) =>
      setActiveRow(_table, id, active: active);

  /// Xóa bánh + toàn bộ dòng công thức của bánh, trong 1 transaction.
  /// Bánh đã có trong đơn / lượt nấu thì KHÔNG xóa (ném lỗi) – kiểm tra lại ngay
  /// trong transaction vì máy khác có thể vừa thêm đơn.
  Future<void> delete(String id) => appDb.writeTransaction((tx) async {
        final usage = await tx.get(_usageSql, [id, id]);
        final used = (usage['order_lines'] as int? ?? 0) + (usage['cooking_lines'] as int? ?? 0);
        if (used > 0) {
          throw StateError('Bánh đã có trong đơn hàng hoặc lượt nấu nên không xóa được.');
        }
        await tx.execute('DELETE FROM product_ingredients WHERE product_id = ?', [id]);
        await tx.execute('DELETE FROM products WHERE id = ?', [id]);
      });

  // ---------------------------------------------------------------------------
  // Công thức
  // ---------------------------------------------------------------------------

  /// Dòng công thức đang có của nguyên liệu này (để mở ra sửa thay vì thêm trùng).
  Future<String?> findRecipeLine(String productId, String ingredientId) async {
    final row = await appDb.getOptional(
      'SELECT id FROM product_ingredients WHERE product_id = ? AND ingredient_id = ?',
      [productId, ingredientId],
    );
    return row?['id'] as String?;
  }

  Future<void> addRecipeLine({
    required String storeId,
    required String productId,
    required String ingredientId,
    required double quantity,
  }) =>
      appDb.execute(
        'INSERT INTO product_ingredients (id, store_id, product_id, ingredient_id, quantity) '
        'VALUES (?, ?, ?, ?, ?)',
        [newId(), storeId, productId, ingredientId, quantity],
      );

  Future<void> updateRecipeQuantity(String lineId, double quantity) => appDb.execute(
        'UPDATE product_ingredients SET quantity = ? WHERE id = ?',
        [quantity, lineId],
      );

  Future<void> deleteRecipeLine(String lineId) =>
      appDb.execute('DELETE FROM product_ingredients WHERE id = ?', [lineId]);

  /// Thay công thức của bánh [toProductId] bằng bản sao công thức của [fromProductId]
  /// (1 transaction: xóa dòng cũ, thêm dòng mới).
  Future<void> copyRecipe({
    required String storeId,
    required String fromProductId,
    required String toProductId,
  }) =>
      appDb.writeTransaction((tx) async {
        final source = await tx.getAll(
          'SELECT ingredient_id, quantity FROM product_ingredients WHERE product_id = ?',
          [fromProductId],
        );
        await tx.execute('DELETE FROM product_ingredients WHERE product_id = ?', [toProductId]);
        for (final row in source) {
          await tx.execute(
            'INSERT INTO product_ingredients (id, store_id, product_id, ingredient_id, quantity) '
            'VALUES (?, ?, ?, ?, ?)',
            [newId(), storeId, toProductId, row['ingredient_id'], row['quantity']],
          );
        }
      });

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
