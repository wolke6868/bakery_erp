// Hiển thị kết quả bộ tính công thức. Chỉ làm tròn Ở ĐÂY (khi hiển thị), tối đa 3 số lẻ.

import '../utils/vn_number.dart';
import 'recipe_calc.dart';

/// "50.000 g ≈ 50 kg". Không có hệ số, hoặc mua và dùng cùng đơn vị → chỉ "500 g".
String formatMaterialTotal(MaterialTotal total) {
  final i = total.ingredient;
  final base = '${formatVnNumber(total.quantity)} ${i.baseUnit}';
  final purchase = total.purchaseQuantity;
  if (purchase == null || i.purchaseFactor == 1 || i.purchaseUnit == i.baseUnit) return base;
  return '$base ≈ ${formatVnNumber(purchase)} ${i.purchaseUnit}';
}

/// "50.000 g ≈ 10 mẻ". Thiếu "1 mẻ ra" → chỉ lượng.
String formatSemiTotal(SemiTotal total) {
  final base = '${formatVnNumber(total.quantity)} ${total.ingredient.baseUnit}';
  final batches = total.batches;
  return batches == null ? base : '$base ≈ ${formatVnNumber(batches)} mẻ';
}

/// "= 500 g Nếp + 200 ml Nước cốt dừa + 5 g Muối". Rỗng → "".
String formatExpansion(List<MaterialTotal> parts) {
  if (parts.isEmpty) return '';
  return '= ${parts.map((p) => '${formatVnNumber(p.quantity)} ${p.ingredient.baseUnit} '
      '${p.ingredient.name}').join(' + ')}';
}
