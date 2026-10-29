// Test GIỮ LẠI: quy tắc sắp xếp dùng chung của bảng tổng nguyên liệu và bảng "Bánh cần nấu".
import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:bakery_erp/core/widgets/requirements_view.dart';
import 'package:bakery_erp/core/widgets/striped_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CalcIngredient ing(String id, String name, {IngredientKind kind = IngredientKind.raw, bool pinned = false}) =>
    CalcIngredient(
      id: id,
      name: name,
      kind: kind,
      baseUnit: 'g',
      purchaseUnit: 'kg',
      purchaseFactor: 1000,
      batchYield: kind == IngredientKind.semi ? 1000 : null,
      isPinned: pinned,
    );

SplitCount count(String name, int main, [int late = 0]) => SplitCount(name, name)
  ..main = main
  ..late = late;

void main() {
  test('ghim đứng đầu, rồi theo tên tiếng Việt (cả trong nhóm ghim)', () {
    final items = [
      ing('1', 'Muối'),
      ing('2', 'Gạo nếp', pinned: true),
      ing('3', 'Đậu xanh'),
      ing('4', 'Ăn kèm'),
      ing('5', 'Thịt ba chỉ', pinned: true),
      ing('6', 'Dừa'),
    ];
    final sorted = sortPinnedThenName(items, isPinned: (i) => i.isPinned, nameOf: (i) => i.name);
    expect(sorted.map((i) => i.name), ['Gạo nếp', 'Thịt ba chỉ', 'Ăn kèm', 'Dừa', 'Đậu xanh', 'Muối']);
  });

  group('sắp xếp bảng Bánh cần nấu', () {
    final rows = [count('Bánh ú', 5), count('Bánh tét', 10, 3), count('Bánh chưng', 13), count('Bánh bò', 2)];

    test('mặc định theo tên A→Z', () {
      expect(CountSort.fromCode(null), CountSort.name);
      expect(sortCounts(rows, CountSort.name).map((r) => r.name), ['Bánh bò', 'Bánh chưng', 'Bánh tét', 'Bánh ú']);
    });

    test('theo số lượng nhiều → ít (bằng nhau thì theo tên)', () {
      expect(sortCounts(rows, CountSort.quantity).map((r) => r.name), [
        'Bánh chưng', // 13
        'Bánh tét', // 13 (10 + 3) – cùng tổng, xếp sau theo tên
        'Bánh ú',
        'Bánh bò',
      ]);
    });

    test('lưu / đọc lựa chọn', () {
      for (final s in CountSort.values) {
        expect(CountSort.fromCode(s.code), s);
      }
    });
  });

  testWidgets('1 bảng: ghim đầu + đậm, Vật tư nối tiếp có dòng phân cách, bán thành phẩm thu gọn', (tester) async {
    final result = CalcResult(
      raw: [MaterialTotal(ing('1', 'Muối'), 10), MaterialTotal(ing('2', 'Gạo nếp', pinned: true), 5000)],
      packaging: [MaterialTotal(ing('3', 'Lá chuối', kind: IngredientKind.packaging), 20)],
      semis: [SemiTotal(ing('4', 'Nhân đậu', kind: IngredientKind.semi), 3000)],
      issues: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: RequirementsView(result: result)),
        ),
      ),
    );
    expect(find.byType(StripedTable), findsOneWidget); // bán thành phẩm đang thu gọn
    final table = tester.widget<StripedTable>(find.byType(StripedTable));
    expect(table.rows.map((r) => r.first), ['Gạo nếp', 'Muối', 'Lá chuối']);
    expect(table.boldRows, {0});
    expect(table.sectionBefore, {2: 'Vật tư'});
    expect(find.text('Nhân đậu'), findsNothing);

    await tester.tap(find.textContaining('Cần chuẩn bị (bán thành phẩm)'));
    await tester.pumpAndSettle();
    expect(find.text('Nhân đậu'), findsOneWidget);
    expect(find.text('3.000 g ≈ 3 mẻ'), findsOneWidget);
  });
}
