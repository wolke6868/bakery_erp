import '../../../core/calc/recipe_calc.dart';
import '../../../core/utils/vn_number.dart';

export '../../../core/calc/recipe_calc.dart' show IngredientKind;

/// Nguyên liệu (bảng ingredients). 3 loại: Nguyên liệu / Vật tư / Bán thành phẩm.
class Ingredient {
  const Ingredient({
    required this.id,
    this.storeId = '',
    required this.name,
    required this.baseUnit,
    required this.purchaseUnit,
    required this.purchaseFactor,
    this.kind = IngredientKind.raw,
    this.batchYield,
    this.isActive = true,
    this.isPinned = false,
    this.semiComponentCount = 0,
  });

  factory Ingredient.fromRow(Map<String, dynamic> row) => Ingredient(
        id: row['id'] as String,
        storeId: row['store_id'] as String? ?? '',
        name: row['name'] as String? ?? '',
        baseUnit: row['base_unit'] as String? ?? '',
        purchaseUnit: row['purchase_unit'] as String? ?? '',
        purchaseFactor: (row['purchase_factor'] as num?)?.toDouble() ?? 1,
        kind: IngredientKind.fromCode(row['kind'] as String?),
        batchYield: (row['batch_yield'] as num?)?.toDouble(),
        isActive: (row['is_active'] as int? ?? 1) != 0,
        isPinned: (row['is_pinned'] as int? ?? 0) != 0,
        semiComponentCount: row['semi_component_count'] as int? ?? 0,
      );

  final String id;
  final String storeId;
  final String name;

  /// Đơn vị dùng trong công thức: g, ml, quả...
  final String baseUnit;

  /// Đơn vị khi mua: kg, hộp, bao... (bán thành phẩm: trống).
  final String purchaseUnit;

  /// 1 đơn vị mua = bao nhiêu đơn vị gốc (bán thành phẩm: không dùng).
  final double purchaseFactor;

  final IngredientKind kind;

  /// Bán thành phẩm: 1 mẻ ra bao nhiêu (theo đơn vị gốc).
  final double? batchYield;
  final bool isActive;

  /// Nguyên liệu chính (ghim): đứng đầu, in đậm trong mọi bảng tổng nguyên liệu.
  /// Chỉ cho Nguyên liệu / Vật tư.
  final bool isPinned;

  /// Bán thành phẩm: số dòng trong công thức mẻ (0 = chưa có công thức).
  final int semiComponentCount;

  bool get isSemi => kind == IngredientKind.semi;

  /// "mua theo bao, dùng theo g" / "tự làm, 1 mẻ ra 5.000 g".
  String get unitSummary =>
      isSemi ? 'tự làm, ${batchYieldText.toLowerCase()}' : 'mua theo $purchaseUnit, dùng theo $baseUnit';

  /// "1 bao = 25.000 g".
  String get conversionText => conversionSentence(purchaseUnit, purchaseFactor, baseUnit);

  /// "1 mẻ ra 5.000 g".
  String get batchYieldText => batchYieldSentence(batchYield, baseUnit);
}

/// "1 {đơn vị mua} = {hệ số} {đơn vị gốc}". Thiếu thông tin thì để dấu "?" / chữ mô tả.
String conversionSentence(String purchaseUnit, double? factor, String baseUnit) {
  final p = purchaseUnit.trim().isEmpty ? '(đơn vị mua)' : purchaseUnit.trim();
  final b = baseUnit.trim().isEmpty ? '(đơn vị gốc)' : baseUnit.trim();
  final f = factor == null ? '?' : formatVnNumber(factor);
  return '1 $p = $f $b';
}

/// "1 mẻ ra 5.000 g".
String batchYieldSentence(double? batchYield, String baseUnit) {
  final b = baseUnit.trim().isEmpty ? '(đơn vị gốc)' : baseUnit.trim();
  final y = batchYield == null ? '?' : formatVnNumber(batchYield);
  return '1 mẻ ra $y $b';
}

/// Đơn vị gốc chọn nhanh.
const quickBaseUnits = ['g', 'ml', 'quả', 'cái'];

/// Đơn vị mua chọn nhanh.
const quickPurchaseUnits = ['kg', 'lít', 'hộp', 'vỉ', 'bao', 'chai', 'gói', 'quả', 'cái'];

/// Hệ số quy đổi biết sẵn: kg→g = 1000, lít→ml = 1000, cùng đơn vị = 1.
/// Không biết thì trả về null (người dùng tự nhập).
double? knownFactor(String purchaseUnit, String baseUnit) {
  final p = _canonicalUnit(purchaseUnit);
  final b = _canonicalUnit(baseUnit);
  if (p.isEmpty || b.isEmpty) return null;
  if (p == b) return 1;
  if (p == 'kg' && b == 'g') return 1000;
  if (p == 'lít' && b == 'ml') return 1000;
  return null;
}

/// Gộp các cách viết của cùng một đơn vị.
String _canonicalUnit(String unit) {
  final u = unit.trim().toLowerCase();
  return switch (u) {
    'l' || 'lit' || 'lít' || 'liter' || 'litre' => 'lít',
    'gam' || 'gram' || 'gr' => 'g',
    'kilogram' || 'kí' || 'ký' || 'kilo' => 'kg',
    _ => u,
  };
}
