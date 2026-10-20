import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../models/ingredient.dart';

/// Nguyên liệu đang được dùng ở đâu.
class IngredientUsage {
  const IngredientUsage({required this.recipes, required this.purchases});

  /// Số công thức (bánh + topping) có nguyên liệu này.
  final int recipes;

  /// Số dòng phiếu đi chợ có nguyên liệu này.
  final int purchases;

  int get total => recipes + purchases;
}

/// Đọc / ghi nguyên liệu trên database trên máy (PowerSync tự đồng bộ, chạy được offline).
class IngredientRepository {
  const IngredientRepository();

  static const _table = 'ingredients';

  Stream<List<Ingredient>> watchAll(String storeId) => appDb
      .watch(
        'SELECT id, name, base_unit, purchase_unit, purchase_factor, is_active '
        'FROM ingredients WHERE store_id = ?',
        parameters: [storeId],
      )
      .map((rows) => rows.map(Ingredient.fromRow).toList());

  /// Một nguyên liệu (null nếu đã bị xóa).
  Stream<Ingredient?> watchOne(String id) => appDb
      .watch('SELECT * FROM ingredients WHERE id = ?', parameters: [id])
      .map((rows) => rows.isEmpty ? null : Ingredient.fromRow(rows.first));

  /// Đang dùng trong bao nhiêu công thức / phiếu đi chợ (tự cập nhật).
  Stream<IngredientUsage> watchUsage(String id) => appDb
      .watch(
        'SELECT '
        '(SELECT count(*) FROM product_ingredients WHERE ingredient_id = ?) '
        '+ (SELECT count(*) FROM topping_ingredients WHERE ingredient_id = ?) AS recipes, '
        '(SELECT count(*) FROM purchase_items WHERE ingredient_id = ?) AS purchases',
        parameters: [id, id, id],
      )
      .map(
        (rows) => IngredientUsage(
          recipes: rows.first['recipes'] as int? ?? 0,
          purchases: rows.first['purchases'] as int? ?? 0,
        ),
      );

  /// Các đơn vị cửa hàng đã từng dùng (để làm nút chọn nhanh): base = đơn vị gốc,
  /// purchase = đơn vị mua. Đã gộp khoảng trắng thừa, không trùng (không phân biệt hoa thường).
  Future<({List<String> base, List<String> purchase})> usedUnits(String storeId) async {
    final rows = await appDb.getAll(
      'SELECT base_unit, purchase_unit FROM ingredients WHERE store_id = ?',
      [storeId],
    );
    return (
      base: _distinct(rows.map((r) => r['base_unit'] as String?)),
      purchase: _distinct(rows.map((r) => r['purchase_unit'] as String?)),
    );
  }

  static List<String> _distinct(Iterable<String?> units) {
    final seen = <String>{};
    final result = <String>[];
    for (final unit in units) {
      final clean = cleanName(unit ?? '');
      if (clean.isNotEmpty && seen.add(nameKey(clean))) result.add(clean);
    }
    return result..sort(compareVietnamese);
  }

  /// Nguyên liệu KHÁC trong cùng cửa hàng có tên trùng (tính cả đã ngừng dùng).
  Future<DuplicateName?> findSameName(String storeId, String name, {String? excludeId}) =>
      findDuplicateName(_table, storeId: storeId, name: name, excludeId: excludeId);

  Future<String> insert({
    required String storeId,
    required String name,
    required String baseUnit,
    required String purchaseUnit,
    required double purchaseFactor,
  }) async {
    final id = newId();
    await appDb.execute(
      'INSERT INTO ingredients (id, store_id, name, base_unit, purchase_unit, purchase_factor, is_active) '
      'VALUES (?, ?, ?, ?, ?, ?, 1)',
      [id, storeId, name, baseUnit, purchaseUnit, purchaseFactor],
    );
    return id;
  }

  /// Sửa (chỉ những cột thay đổi được gửi lên server).
  Future<void> update(
    String id, {
    required String name,
    required String baseUnit,
    required String purchaseUnit,
    required double purchaseFactor,
  }) =>
      appDb.execute(
        'UPDATE ingredients SET name = ?, base_unit = ?, purchase_unit = ?, purchase_factor = ? '
        'WHERE id = ?',
        [name, baseUnit, purchaseUnit, purchaseFactor, id],
      );

  Future<void> setActive(String id, {required bool active}) =>
      setActiveRow(_table, id, active: active);

  Future<void> delete(String id) => deleteById(_table, id);
}
