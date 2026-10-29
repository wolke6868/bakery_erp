// Test GIỮ LẠI: bảng sọc dùng chung không tràn chữ ở điện thoại 390px, chữ to 130%.
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:bakery_erp/core/widgets/requirements_view.dart';
import 'package:bakery_erp/core/widgets/striped_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpPhone(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(1.3)),
        child: Scaffold(
          body: ListView(padding: const EdgeInsets.all(16), children: [child]),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('bảng 4 cột: tên dài xuống dòng, số lớn không tràn', (tester) async {
    await pumpPhone(
      tester,
      const StripedTable(
        columns: [
          StripedColumn('Bánh'),
          StripedColumn('Chính', numeric: true),
          StripedColumn('Thêm', numeric: true),
          StripedColumn('Tổng', numeric: true),
        ],
        rows: [
          ['Bánh tét nhân đậu xanh thịt mỡ trứng muối loại đặc biệt 1 kg', '1.250', '375', '1.625'],
          ['Bánh ú', '10', '–', '10'],
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('1.625'), findsOneWidget);
  });

  testWidgets('Nguyên liệu dự kiến dạng bảng sọc: không tràn', (tester) async {
    const rice = CalcIngredient(
      id: 'i1',
      name: 'Gạo nếp cái hoa vàng loại ngon nhất của vùng Hải Hậu',
      kind: IngredientKind.raw,
      baseUnit: 'g',
      purchaseUnit: 'kg',
      purchaseFactor: 1000,
    );
    const leaf = CalcIngredient(
      id: 'i2',
      name: 'Lá chuối',
      kind: IngredientKind.packaging,
      baseUnit: 'lá',
      purchaseUnit: 'xấp',
      purchaseFactor: 50,
    );
    const result = CalcResult(
      raw: [MaterialTotal(rice, 1234567.891)],
      packaging: [MaterialTotal(leaf, 12345)],
      semis: [],
      issues: [],
    );
    await pumpPhone(tester, const RequirementsView(result: result, striped: true));
    expect(tester.takeException(), isNull);
    expect(find.text('Nguyên liệu'), findsOneWidget);
    expect(find.text('Vật tư'), findsOneWidget);
  });
}
