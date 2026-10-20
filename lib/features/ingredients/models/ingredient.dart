import '../../../core/utils/vn_number.dart';

/// Nguyên liệu (bảng ingredients).
class Ingredient {
  const Ingredient({
    required this.id,
    required this.name,
    required this.baseUnit,
    required this.purchaseUnit,
    required this.purchaseFactor,
    this.isActive = true,
  });

  factory Ingredient.fromRow(Map<String, dynamic> row) => Ingredient(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        baseUnit: row['base_unit'] as String? ?? '',
        purchaseUnit: row['purchase_unit'] as String? ?? '',
        purchaseFactor: (row['purchase_factor'] as num?)?.toDouble() ?? 1,
        isActive: (row['is_active'] as int? ?? 1) != 0,
      );

  final String id;
  final String name;

  /// Đơn vị dùng trong công thức: g, ml, quả...
  final String baseUnit;

  /// Đơn vị khi mua: kg, hộp, bao...
  final String purchaseUnit;

  /// 1 đơn vị mua = bao nhiêu đơn vị gốc.
  final double purchaseFactor;
  final bool isActive;

  /// "mua theo bao, dùng theo g".
  String get unitSummary => 'mua theo $purchaseUnit, dùng theo $baseUnit';

  /// "1 bao = 25.000 g".
  String get conversionText => conversionSentence(purchaseUnit, purchaseFactor, baseUnit);
}

/// "1 {đơn vị mua} = {hệ số} {đơn vị gốc}". Thiếu thông tin thì để dấu "?" / chữ mô tả.
String conversionSentence(String purchaseUnit, double? factor, String baseUnit) {
  final p = purchaseUnit.trim().isEmpty ? '(đơn vị mua)' : purchaseUnit.trim();
  final b = baseUnit.trim().isEmpty ? '(đơn vị gốc)' : baseUnit.trim();
  final f = factor == null ? '?' : formatVnNumber(factor);
  return '1 $p = $f $b';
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
