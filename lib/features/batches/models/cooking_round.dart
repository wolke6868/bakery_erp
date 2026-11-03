import '../../../core/calc/cooking_calc.dart';
import '../../../core/utils/vn_date.dart';

/// 1 dòng của lượt nấu (cooking_round_items): bao nhiêu cái 1 loại bánh.
class CookingRoundItem {
  const CookingRoundItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
  });

  final String id;
  final String productId;
  final String productName;
  final int quantity;
}

/// 1 lượt nấu của đợt (cooking_rounds) kèm các dòng.
class CookingRound {
  const CookingRound({
    required this.id,
    required this.roundNo,
    required this.cookedAt,
    this.note,
    this.items = const [],
  });

  final String id;
  final int roundNo;

  /// Thời điểm nấu (UTC); hiển thị giờ Việt Nam.
  final DateTime cookedAt;
  final String? note;
  final List<CookingRoundItem> items;

  /// "Lượt 2 – Thứ Ba, 03/11 – 10:30: 50 Bánh tét nhân đậu, 20 Bánh tét nhân chuối".
  String get summary =>
      'Lượt $roundNo – ${formatVnDateTime(cookedAt)}: ${items.map((i) => '${i.quantity} ${i.productName}').join(', ')}';

  /// Đầu vào cho bộ tính (lib/core/calc/cooking_calc.dart).
  Iterable<CookedItem> get cookedItems => items.map((i) => CookedItem(i.productId, i.quantity, name: i.productName));
}
