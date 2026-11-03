// CHẾ ĐỘ NẤU BÁNH (bước 4.1) – hàm thuần, không phụ thuộc giao diện / database.
// QUYẾT ĐỊNH ĐÃ CHỐT: ghi số đã nấu là TÙY CHỌN, chỉ để ước chừng tiến độ; KHÔNG đếm theo biến
// thể topping; KHÔNG ghi bánh hỏng. "Còn thiếu" = Tổng cần nấu (đơn hợp lệ) − Đã nấu.

import '../utils/vietnamese_text.dart';
import 'batch_calc.dart';

/// 1 dòng số đã nấu của 1 lượt (cooking_round_items).
class CookedItem {
  const CookedItem(this.productId, this.quantity, {this.name});
  final String productId;
  final int quantity;

  /// Tên bánh (để hiện bánh đã nấu mà không còn trong đơn nào).
  final String? name;
}

/// Tổng đã nấu theo loại bánh (cộng mọi lượt; bỏ số ≤ 0).
Map<String, int> cookedByProduct(Iterable<CookedItem> items) {
  final totals = <String, int>{};
  for (final i in items) {
    if (i.quantity > 0) totals[i.productId] = (totals[i.productId] ?? 0) + i.quantity;
  }
  return totals;
}

/// 1 dòng bảng "Bánh cần nấu" có cột Đã nấu / Còn thiếu.
class CookingRow {
  const CookingRow({
    required this.productId,
    required this.name,
    required this.main,
    required this.late,
    required this.cooked,
  });

  final String productId;
  final String name;

  /// Cần nấu cho đơn chính / đơn đặt thêm (chỉ đơn hợp lệ).
  final int main;
  final int late;
  final int cooked;

  int get total => main + late;

  /// Còn thiếu = Tổng − Đã nấu (âm = dư).
  int get missing => total - cooked;

  /// Nấu dư (Đã nấu > Tổng) – hiện "Dư N" màu xanh.
  bool get isSurplus => missing < 0;
}

/// Ghép "Bánh cần nấu" ([products] từ summarizeBatch) với tổng đã nấu [cooked]. Bánh đã nấu mà
/// không còn trong đơn hợp lệ nào vẫn hiện (Tổng 0 → "Dư N"); tên lấy từ [names].
List<CookingRow> cookingRows(
  List<SplitCount> products,
  Map<String, int> cooked, {
  Map<String, String> names = const {},
}) {
  final rows = [
    for (final p in products)
      CookingRow(productId: p.id, name: p.name, main: p.main, late: p.late, cooked: cooked[p.id] ?? 0),
  ];
  final known = {for (final p in products) p.id};
  for (final e in cooked.entries) {
    if (!known.contains(e.key) && e.value > 0) {
      rows.add(
        CookingRow(productId: e.key, name: names[e.key] ?? '(bánh không còn)', main: 0, late: 0, cooked: e.value),
      );
    }
  }
  return rows;
}

/// Sắp bảng nấu theo [sort] (giống bảng Bánh cần nấu: tên A→Z / số lượng nhiều → ít).
List<CookingRow> sortCookingRows(Iterable<CookingRow> rows, CountSort sort) {
  return [...rows]..sort((a, b) {
    if (sort == CountSort.quantity) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) return byTotal;
    }
    return compareVietnamese(a.name, b.name);
  });
}

/// Tiến độ ước chừng "Đã nấu ~X/Y bánh": X = Σ min(đã nấu, cần nấu) từng loại (nấu dư 1 loại
/// không bù cho loại khác), Y = Σ cần nấu.
class CookingProgress {
  const CookingProgress(this.cooked, this.needed);

  factory CookingProgress.of(Iterable<CookingRow> rows) {
    var cooked = 0;
    var needed = 0;
    for (final r in rows) {
      needed += r.total;
      cooked += r.cooked < r.total ? r.cooked : r.total;
    }
    return CookingProgress(cooked, needed);
  }

  final int cooked;
  final int needed;

  /// 0..1 (không cần nấu gì → 0).
  double get ratio => needed == 0 ? 0 : cooked / needed;
}

/// Số lượt tiếp theo của đợt (round_no tự tăng; 2 máy offline có thể trùng – chấp nhận).
int nextRoundNo(Iterable<int> existing) => existing.fold(0, (m, n) => n > m ? n : m) + 1;

/// Form "Ghi số đã nấu": phải có ít nhất 1 ô > 0. Trả về câu lỗi hoặc null.
String? validateCookedQuantities(Map<String, int> quantities) =>
    quantities.values.any((q) => q > 0) ? null : 'Nhập ít nhất 1 loại bánh có số lượng lớn hơn 0';
