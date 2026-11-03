// Test GIỮ LẠI: chế độ nấu bánh (bước 4.1) – tổng đã nấu theo loại, còn thiếu / dư, tiến độ.
import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/cooking_calc.dart';
import 'package:flutter_test/flutter_test.dart';

SplitCount need(String id, String name, int main, [int late = 0]) => SplitCount(id, name)
  ..main = main
  ..late = late;

void main() {
  test('tổng đã nấu theo loại: cộng mọi lượt, bỏ số ≤ 0', () {
    expect(
      cookedByProduct(const [
        CookedItem('dau', 50),
        CookedItem('chuoi', 20),
        CookedItem('dau', 30),
        CookedItem('chuoi', 0),
        CookedItem('x', -3),
      ]),
      {'dau': 80, 'chuoi': 20},
    );
    expect(cookedByProduct(const []), isEmpty);
  });

  test('còn thiếu = Tổng − Đã nấu; âm = dư; bánh đã nấu mà không còn trong đơn vẫn hiện', () {
    final rows = cookingRows(
      [need('dau', 'Bánh tét nhân đậu', 100, 20), need('chuoi', 'Bánh tét nhân chuối', 30)],
      {'dau': 80, 'chuoi': 35, 'cu': 5},
      names: {'cu': 'Bánh ú'},
    );
    final dau = rows.firstWhere((r) => r.productId == 'dau');
    expect((dau.total, dau.cooked, dau.missing, dau.isSurplus), (120, 80, 40, false));
    final chuoi = rows.firstWhere((r) => r.productId == 'chuoi');
    expect((chuoi.missing, chuoi.isSurplus), (-5, true));
    final cu = rows.firstWhere((r) => r.productId == 'cu');
    expect((cu.name, cu.total, cu.missing), ('Bánh ú', 0, -5));
    final none = cookingRows([need('dau', 'Bánh tét', 10)], const {}).single;
    expect((none.cooked, none.missing), (0, 10));
  });

  test('tiến độ ~X/Y: nấu dư 1 loại không bù loại khác', () {
    final rows = cookingRows([need('a', 'A', 100), need('b', 'B', 50)], {'a': 120, 'b': 10});
    final p = CookingProgress.of(rows);
    expect((p.cooked, p.needed), (110, 150));
    expect(p.ratio, closeTo(110 / 150, 1e-9));
    expect(CookingProgress.of(const []).ratio, 0);
  });

  test('sắp xếp bảng nấu theo tên / số lượng', () {
    final rows = cookingRows([
      need('a', 'Bánh ú', 5),
      need('b', 'Bánh tét', 50),
      need('c', 'Bánh chưng', 50),
    ], const {});
    expect(sortCookingRows(rows, CountSort.name).map((r) => r.name), ['Bánh chưng', 'Bánh tét', 'Bánh ú']);
    expect(sortCookingRows(rows, CountSort.quantity).map((r) => r.name), ['Bánh chưng', 'Bánh tét', 'Bánh ú']);
    final rows2 = cookingRows([need('a', 'Bánh ú', 60), need('b', 'Bánh tét', 50)], const {});
    expect(sortCookingRows(rows2, CountSort.quantity).map((r) => r.name), ['Bánh ú', 'Bánh tét']);
  });

  test('số lượt tự tăng; form phải có ít nhất 1 ô > 0', () {
    expect(nextRoundNo(const []), 1);
    expect(nextRoundNo(const [1, 3, 2]), 4);
    expect(validateCookedQuantities({'a': 0, 'b': 0}), isNotNull);
    expect(validateCookedQuantities(const {}), isNotNull);
    expect(validateCookedQuantities({'a': 0, 'b': 5}), isNull);
  });
}
