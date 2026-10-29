import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../products/models/product.dart';
import '../models/ingredient.dart';

/// Nguyên liệu đang được dùng ở đâu.
class IngredientUsage {
  const IngredientUsage({
    required this.recipes,
    required this.semiParents,
    required this.purchases,
    required this.ownComponents,
  });

  /// Số công thức bánh / topping có nguyên liệu này.
  final int recipes;

  /// Số bán thành phẩm có nguyên liệu này trong công thức mẻ.
  final int semiParents;

  /// Số dòng phiếu đi chợ có nguyên liệu này.
  final int purchases;

  /// Bán thành phẩm: số dòng trong công thức mẻ của chính nó.
  final int ownComponents;

  /// Số công thức (bánh, topping, bán thành phẩm) dùng nguyên liệu này → khóa đơn vị gốc.
  int get allRecipes => recipes + semiParents;

  /// Có thì không cho xóa (công thức mẻ của chính nó bị xóa theo, không tính).
  int get blockingDelete => recipes + semiParents + purchases;

  /// Có thì khóa đổi Loại.
  bool get locksKind => recipes + semiParents + purchases + ownComponents > 0;

  /// Lý do khóa đổi Loại, ví dụ "Đang dùng trong 2 công thức bánh, 1 phiếu đi chợ".
  String get kindLockReason {
    final parts = [
      if (recipes > 0) '$recipes công thức bánh/topping',
      if (semiParents > 0) '$semiParents công thức bán thành phẩm',
      if (purchases > 0) '$purchases dòng phiếu đi chợ',
      if (ownComponents > 0) 'công thức mẻ của chính nó ($ownComponents thành phần)',
    ];
    return 'Không đổi loại được vì đang được dùng: ${parts.join(', ')}.';
  }
}

/// Bán thành phẩm dùng một nguyên liệu (cho màn chi tiết nguyên liệu).
class SemiUsingIngredient {
  const SemiUsingIngredient({required this.id, required this.name, required this.quantity});
  final String id;
  final String name;

  /// Lượng cho 1 mẻ.
  final double quantity;
}

/// Đọc / ghi nguyên liệu trên database trên máy (PowerSync tự đồng bộ, chạy được offline).
class IngredientRepository {
  const IngredientRepository();

  static const _table = 'ingredients';

  static const _usageSql = 'SELECT '
      '(SELECT count(*) FROM product_ingredients WHERE ingredient_id = ?) '
      '+ (SELECT count(*) FROM topping_ingredients WHERE ingredient_id = ?) AS recipes, '
      '(SELECT count(*) FROM semi_components WHERE component_id = ?) AS semi_parents, '
      '(SELECT count(*) FROM purchase_items WHERE ingredient_id = ?) AS purchases, '
      '(SELECT count(*) FROM semi_components WHERE semi_id = ?) AS own_components';

  // Truy vấn nhiều bảng: khai báo rõ bảng cần theo dõi để danh sách luôn tự cập nhật
  // (không phụ thuộc PowerSync tự đoán bằng EXPLAIN – có thể sai trên web).
  static const _listTables = ['ingredients', 'semi_components'];
  static const _usageTables = ['product_ingredients', 'topping_ingredients', 'semi_components', 'purchase_items'];

  static const _listSql = 'SELECT i.id, i.store_id, i.name, i.base_unit, i.purchase_unit, i.purchase_factor, '
      'i.kind, i.batch_yield, i.is_active, '
      '(SELECT count(*) FROM semi_components sc WHERE sc.semi_id = i.id) AS semi_component_count '
      'FROM ingredients i';

  Stream<List<Ingredient>> watchAll(String storeId) => appDb
      .watch('$_listSql WHERE i.store_id = ?', parameters: [storeId], triggerOnTables: _listTables)
      .map((rows) => rows.map(Ingredient.fromRow).toList());

  /// Một nguyên liệu (null nếu đã bị xóa).
  Stream<Ingredient?> watchOne(String id) => appDb
      .watch('$_listSql WHERE i.id = ?', parameters: [id], triggerOnTables: _listTables)
      .map((rows) => rows.isEmpty ? null : Ingredient.fromRow(rows.first));

  /// Đang dùng ở đâu (tự cập nhật).
  Stream<IngredientUsage> watchUsage(String id) =>
      appDb.watch(_usageSql, parameters: [id, id, id, id, id], triggerOnTables: _usageTables).map((rows) => _usage(rows.first));

  Future<IngredientUsage> getUsage(String id) async =>
      _usage(await appDb.get(_usageSql, [id, id, id, id, id]));

  static IngredientUsage _usage(Map<String, dynamic> row) => IngredientUsage(
        recipes: row['recipes'] as int? ?? 0,
        semiParents: row['semi_parents'] as int? ?? 0,
        purchases: row['purchases'] as int? ?? 0,
        ownComponents: row['own_components'] as int? ?? 0,
      );

  /// Các bán thành phẩm có nguyên liệu này trong công thức mẻ.
  Stream<List<SemiUsingIngredient>> watchSemisUsing(String ingredientId) => appDb
      .watch(
        'SELECT i.id, i.name, sc.quantity FROM semi_components sc '
        'JOIN ingredients i ON i.id = sc.semi_id WHERE sc.component_id = ?',
        parameters: [ingredientId],
        triggerOnTables: const ['semi_components', 'ingredients'],
      )
      .map((rows) => rows
          .map((r) => SemiUsingIngredient(
                id: r['id'] as String,
                name: r['name'] as String? ?? '',
                quantity: (r['quantity'] as num?)?.toDouble() ?? 0,
              ))
          .toList());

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

  /// Thêm nguyên liệu. Bán thành phẩm: [batchYield] bắt buộc, không có đơn vị mua / hệ số.
  Future<String> insert({
    required String storeId,
    required String name,
    required IngredientKind kind,
    required String baseUnit,
    String? purchaseUnit,
    double? purchaseFactor,
    double? batchYield,
    bool isPinned = false,
  }) async {
    final id = newId();
    final semi = kind == IngredientKind.semi;
    await appDb.execute(
      'INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, '
      'purchase_factor, batch_yield, is_pinned, is_active) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1)',
      [
        id,
        storeId,
        name,
        kind.code,
        baseUnit,
        semi ? null : purchaseUnit,
        semi ? null : purchaseFactor,
        semi ? batchYield : null,
        // Ghim chỉ cho Nguyên liệu / Vật tư.
        !semi && isPinned ? 1 : 0,
      ],
    );
    return id;
  }

  /// Sửa (chỉ những cột thay đổi được gửi lên server).
  Future<void> update(
    String id, {
    required String name,
    required IngredientKind kind,
    required String baseUnit,
    String? purchaseUnit,
    double? purchaseFactor,
    double? batchYield,
    bool isPinned = false,
  }) {
    final semi = kind == IngredientKind.semi;
    return appDb.execute(
      'UPDATE ingredients SET name = ?, kind = ?, base_unit = ?, purchase_unit = ?, '
      'purchase_factor = ?, batch_yield = ?, is_pinned = ? WHERE id = ?',
      [
        name,
        kind.code,
        baseUnit,
        semi ? null : purchaseUnit,
        semi ? null : purchaseFactor,
        semi ? batchYield : null,
        !semi && isPinned ? 1 : 0,
        id,
      ],
    );
  }

  Future<void> setActive(String id, {required bool active}) =>
      setActiveRow(_table, id, active: active);

  /// Xóa nguyên liệu (bán thành phẩm: xóa luôn công thức mẻ của nó), trong 1 transaction.
  /// Đang được dùng (công thức bánh/topping/bán thành phẩm, phiếu đi chợ) thì KHÔNG xóa.
  Future<void> delete(String id) => appDb.writeTransaction((tx) async {
        final usage = _usage(await tx.get(_usageSql, [id, id, id, id, id]));
        if (usage.blockingDelete > 0) {
          throw StateError('Nguyên liệu đang được dùng nên không xóa được.');
        }
        await tx.execute('DELETE FROM semi_components WHERE semi_id = ?', [id]);
        await tx.execute('DELETE FROM ingredients WHERE id = ?', [id]);
      });

  // ---------------------------------------------------------------------------
  // Công thức 1 MẺ của bán thành phẩm (semi_components)
  // ---------------------------------------------------------------------------

  /// Công thức mẻ (kèm tên, loại, đơn vị của thành phần).
  Stream<List<RecipeLine>> watchSemiRecipe(String semiId) => appDb
      .watch(
        'SELECT sc.id, sc.component_id AS ingredient_id, sc.quantity, i.name AS ingredient_name, '
        'i.kind, i.batch_yield, i.base_unit, i.purchase_unit, i.purchase_factor, '
        'i.is_active AS ingredient_active '
        'FROM semi_components sc LEFT JOIN ingredients i ON i.id = sc.component_id '
        'WHERE sc.semi_id = ?',
        parameters: [semiId],
        triggerOnTables: const ['semi_components', 'ingredients'],
      )
      .map((rows) => rows.map(RecipeLine.fromRow).toList());

  Future<String?> findSemiLine(String semiId, String componentId) async {
    final row = await appDb.getOptional(
      'SELECT id FROM semi_components WHERE semi_id = ? AND component_id = ?',
      [semiId, componentId],
    );
    return row?['id'] as String?;
  }

  Future<void> addSemiLine({
    required String storeId,
    required String semiId,
    required String componentId,
    required double quantity,
  }) =>
      appDb.execute(
        'INSERT INTO semi_components (id, store_id, semi_id, component_id, quantity) '
        'VALUES (?, ?, ?, ?, ?)',
        [newId(), storeId, semiId, componentId, quantity],
      );

  Future<void> updateSemiQuantity(String lineId, double quantity) =>
      appDb.execute('UPDATE semi_components SET quantity = ? WHERE id = ?', [quantity, lineId]);

  Future<void> deleteSemiLine(String lineId) =>
      appDb.execute('DELETE FROM semi_components WHERE id = ?', [lineId]);
}
