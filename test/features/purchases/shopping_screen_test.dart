// Test GIỮ LẠI: màn đi chợ (bước 5.1) – màn thật + database PowerSync thật ở 390px, chữ 130%:
// danh sách Cần mua (ghim đứng đầu, không có bán thành phẩm), nhập món → tích xanh + đơn giá,
// "Thêm món ngoài danh sách" món đã mua → hỏi Cộng thêm / Thay số cũ, xóa món.
import 'dart:io';

import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/purchases/data/purchase_repository.dart';
import 'package:bakery_erp/features/purchases/screens/shopping_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pump();
  await tester.tap(find.text(text).first);
  await settle(tester);
}

void main() {
  testWidgets('đi chợ: Cần mua, nhập món, đơn giá, cộng thêm, xóa', (tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String purchaseId;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_shopping_screen_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      Future<void> sql(String s) => appDb.execute(s);
      await sql("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      await sql(
        "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_pinned, is_active) "
        "VALUES ('nep', 's1', 'Gạo nếp', 'raw', 'g', 'kg', 1000, 1, 1)",
      );
      await sql(
        "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
        "VALUES ('dau', 's1', 'Đậu xanh', 'raw', 'g', 'kg', 1000, 1)",
      );
      await sql(
        "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
        "VALUES ('la', 's1', 'Lá chuối', 'packaging', 'lá', 'xấp', 50, 1)",
      );
      await sql(
        "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
        "VALUES ('day', 's1', 'Dây lạt', 'packaging', 'sợi', 'bó', 100, 1)",
      );
      await sql("INSERT INTO products (id, store_id, name, price, is_active) VALUES ('tet', 's1', 'Bánh tét', 1, 1)");
      for (final (id, ing, q) in [('r1', 'nep', 500), ('r2', 'dau', 120), ('r3', 'la', 6)]) {
        await sql(
          "INSERT INTO product_ingredients (id, store_id, product_id, ingredient_id, quantity) "
          "VALUES ('$id', 's1', 'tet', '$ing', $q)",
        );
      }
      final batch = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Tết');
      await const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          batchId: batch,
          lines: [LineDraft(productId: 'tet', productName: 'Bánh tét', listPrice: 1, unitPrice: 1, quantity: 100)],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      purchaseId = await const PurchaseRepository().create(storeId: 's1', batchIds: [batch]);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 3000), textScaler: TextScaler.linear(1.3)),
          child: ShoppingScreen(purchaseId: purchaseId),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Đã mua 0/3 món · 0 đ'), findsOneWidget);
    expect(find.text('Gạo nếp'), findsOneWidget);
    expect(find.text('còn cần 50 kg'), findsOneWidget); // 100 × 500 g
    expect(find.text('còn cần 12 kg'), findsOneWidget); // 100 × 120 g đậu xanh
    expect(find.text('còn cần 12 xấp'), findsOneWidget); // 600 lá ÷ 50
    // Ghim đứng đầu nhóm Nguyên liệu.
    expect(tester.getTopLeft(find.text('Gạo nếp')).dy, lessThan(tester.getTopLeft(find.text('Đậu xanh')).dy));

    // Bấm Gạo nếp → số lượng điền sẵn 50 → nhập 1.000.000 đ → Lưu.
    await tapText(tester, 'Gạo nếp');
    expect(find.widgetWithText(TextFormField, '50'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Tổng tiền *'), '1000000');
    await tester.pump();
    expect(find.text('≈ 20.000 đ/kg'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(find.text('✓ Đã mua 50 kg · 1.000.000 đ (≈ 20.000 đ/kg)'), findsOneWidget);
    expect(find.text('Đã mua 1/3 món · 1.000.000 đ'), findsOneWidget);

    // "Thêm món ngoài danh sách" → Gạo nếp (đã mua) → mua thêm 10 kg 200.000 đ → Cộng thêm.
    await tapText(tester, 'Thêm món ngoài danh sách');
    await tester.tap(find.text('Gạo nếp').last); // dòng trong bảng chọn (nằm trên dòng Cần mua)
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Số lượng (kg) *'), '10');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tổng tiền *'), '200000');
    await tester.pump();
    await tapText(tester, 'Lưu');
    expect(find.text('Cộng thêm'), findsOneWidget);
    await tapText(tester, 'Cộng thêm');
    expect(find.text('✓ Đã mua 60 kg · 1.200.000 đ (≈ 20.000 đ/kg)'), findsOneWidget);

    // Món ngoài danh sách chưa cần: Dây lạt → hiện thêm trong Vật tư.
    await tapText(tester, 'Thêm món ngoài danh sách');
    await tapText(tester, 'Dây lạt');
    await tester.enterText(find.widgetWithText(TextFormField, 'Số lượng (bó) *'), '2');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tổng tiền *'), '30000');
    await tester.pump();
    await tapText(tester, 'Lưu');
    expect(find.text('Đã mua 2/4 món · 1.230.000 đ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Bấm lại Gạo nếp → Xóa.
    await tapText(tester, 'Gạo nếp');
    await tapText(tester, 'Xóa');
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await settle(tester);
    expect(find.text('còn cần 50 kg'), findsOneWidget);
    expect(find.text('Đã mua 1/4 món · 30.000 đ'), findsOneWidget);
  });
}
