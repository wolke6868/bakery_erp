// BỘ TÍNH ĐI CHỢ (bước 5.1) – hàm thuần, không phụ thuộc giao diện / database.
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.6):
// - Số lượng gợi ý = lượng còn cần (đơn vị gốc) quy ra đơn vị mua, LÀM TRÒN LÊN (50,2 kg → 51 kg;
//   7,3 bó → 8 bó); người dùng sửa được.
// - Phiếu gắn nhiều đợt: lượng và tiền của MỖI dòng mua chia cho các đợt của phiếu theo tỷ lệ lượng
//   nguyên liệu đó mỗi đợt cần (theo công thức, chỉ đơn hợp lệ); không đợt nào cần → chia đều.
// - Mua dư tính hết vào chi phí (không theo dõi tồn kho).
// - "Còn cần mua" của 1 nhóm đợt = lượng cần (đơn vị gốc) − lượng đã mua đã chia cho các đợt đó
//   (mọi phiếu). ≤ 0 → "Đủ".
// - Tiền là số nguyên VND: chia tiền theo "phần dư lớn nhất" để tổng các phần ĐÚNG bằng tiền dòng.

/// Sai số cho phép khi so / làm tròn số thực (lượng nguyên liệu là numeric(12,3) → REAL).
const _eps = 1e-9;

/// 1 dòng mua (purchase_items) cho bộ tính.
class PurchaseLineInput {
  const PurchaseLineInput({
    required this.purchaseId,
    required this.ingredientId,
    required this.quantity,
    required this.factor,
    required this.totalPrice,
  });

  final String purchaseId;
  final String ingredientId;

  /// Số lượng theo ĐƠN VỊ MUA.
  final double quantity;

  /// Hệ số lúc mua: 1 đơn vị mua = bao nhiêu đơn vị gốc.
  final double factor;
  final int totalPrice;

  /// Lượng theo đơn vị gốc.
  double get baseQuantity => quantity * factor;
}

/// Phần của 1 đợt trong 1 dòng mua.
class LineShare {
  const LineShare(this.baseQuantity, this.amount);

  /// Lượng (đơn vị gốc) chia cho đợt.
  final double baseQuantity;

  /// Tiền chia cho đợt (VND, số nguyên).
  final int amount;
}

/// Chia 1 dòng mua cho các đợt [batchIds] của phiếu, theo tỷ lệ lượng nguyên liệu đó mỗi đợt cần
/// ([needOf]: batchId → lượng cần, đơn vị gốc). Không đợt nào cần → chia đều. Tổng tiền các phần
/// đúng bằng [line].totalPrice (chia theo phần dư lớn nhất; bằng nhau → đợt đứng trước).
Map<String, LineShare> splitPurchaseLine(
  PurchaseLineInput line,
  List<String> batchIds,
  double Function(String batchId) needOf,
) {
  if (batchIds.isEmpty) return const {};
  final needs = [for (final b in batchIds) needOf(b) > _eps ? needOf(b) : 0.0];
  final sum = needs.fold(0.0, (a, b) => a + b);
  final weights = sum > _eps ? [for (final n in needs) n / sum] : List.filled(batchIds.length, 1 / batchIds.length);

  // Tiền: phần nguyên + chia phần dư cho các phần lẻ lớn nhất.
  final exact = [for (final w in weights) line.totalPrice * w];
  final amounts = [for (final e in exact) (e + _eps).floor()];
  var left = line.totalPrice - amounts.fold(0, (a, b) => a + b);
  final order = List.generate(batchIds.length, (i) => i)
    ..sort((a, b) {
      final byFraction = (exact[b] - exact[b].floor()).compareTo(exact[a] - exact[a].floor());
      return byFraction != 0 ? byFraction : a.compareTo(b);
    });
  for (final i in order) {
    if (left <= 0) break;
    amounts[i]++;
    left--;
  }

  return {for (var i = 0; i < batchIds.length; i++) batchIds[i]: LineShare(line.baseQuantity * weights[i], amounts[i])};
}

/// Chia MỌI dòng mua cho đợt: kết quả batchId → ingredientId → (lượng gốc, tiền) cộng dồn.
/// [batchesOfPurchase]: purchaseId → các đợt của phiếu; [need]: (batchId, ingredientId) → lượng cần.
Map<String, Map<String, LineShare>> allocatePurchases(
  Iterable<PurchaseLineInput> lines,
  Map<String, List<String>> batchesOfPurchase,
  double Function(String batchId, String ingredientId) need,
) {
  final result = <String, Map<String, LineShare>>{};
  for (final line in lines) {
    final batches = batchesOfPurchase[line.purchaseId] ?? const <String>[];
    final shares = splitPurchaseLine(line, batches, (b) => need(b, line.ingredientId));
    shares.forEach((batchId, share) {
      final byIngredient = result.putIfAbsent(batchId, () => {});
      final old = byIngredient[line.ingredientId];
      byIngredient[line.ingredientId] = old == null
          ? share
          : LineShare(old.baseQuantity + share.baseQuantity, old.amount + share.amount);
    });
  }
  return result;
}

/// Còn cần mua (đơn vị gốc) = cần − đã mua đã chia. ≤ 0 → đủ (trả về 0).
double remainingToBuy(double neededBase, double boughtBase) {
  final r = neededBase - boughtBase;
  return r > _eps ? r : 0;
}

/// Gợi ý số lượng mua theo ĐƠN VỊ MUA: lượng còn cần ÷ hệ số, LÀM TRÒN LÊN (50,2 → 51).
/// Không còn cần → 0. Hệ số không hợp lệ → lượng gốc làm tròn lên.
int suggestPurchaseQuantity(double remainingBase, double factor) {
  if (remainingBase <= _eps) return 0;
  final f = factor > 0 ? factor : 1;
  return (remainingBase / f - _eps).ceil();
}

/// Đơn giá thực tế theo đơn vị mua = tiền ÷ số lượng (đơn vị mua). Số lượng ≤ 0 → null.
double? unitPrice(int totalPrice, double quantity) => quantity > _eps ? totalPrice / quantity : null;
