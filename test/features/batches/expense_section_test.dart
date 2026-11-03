// Test GIỮ LẠI: chi phí khác của đợt (bước 5.2) – màn chi tiết đợt thật + database PowerSync thật ở
// 390px, chữ 130%: thêm bằng nút chọn nhanh, sửa, xóa (có xác nhận), "Chia cho nhiều đợt" theo số
// bánh (chọn được đợt Hoàn thành) → 1 dòng mỗi đợt "Củi (chia 2 đợt)"; mục có ở mọi trạng thái đợt.
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/batches/data/expense_repository.dart';
import 'package:bakery_erp/features/batches/screens/batch_detail_screen.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

Future<void> typeInto(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

void main() {
  testWidgets('chi phí khác: thêm / sửa / xóa, chia nhiều đợt theo số bánh', (tester) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchA;
    late String batchB;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_expense_section_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      await appDb.execute(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('tet', 's1', 'Bánh tét', 1500, 1)",
      );
      batchA = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Tết');
      batchB = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Rằm');
      for (final (batch, qty) in [(batchA, 100), (batchB, 50)]) {
        await const OrderRepository().save(
          OrderDraft(
            customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
            batchId: batch,
            lines: [
              LineDraft(productId: 'tet', productName: 'Bánh tét', listPrice: 1500, unitPrice: 1500, quantity: qty),
            ],
          ),
          storeId: 's1',
          userId: 'u1',
          userName: 'Thảo',
        );
      }
      await const BatchRepository().setStatus(batchB, BatchStatus.completed);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 4000), textScaler: TextScaler.linear(1.3)),
          child: BatchDetailScreen(
            batchId: batchA,
            auth: AuthRepository(GoTrueClient(url: 'http://localhost', autoRefreshToken: false)),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);

    // Mục thu gọn, mở ra → trống.
    await tapText(tester, 'Chi phí khác · tổng 0 đ');
    expect(find.text('Chưa có chi phí khác (gas, củi, công nấu…).'), findsOneWidget);

    // Thêm: ô tên ở trên cùng, tự focus, gợi ý mờ; bấm nút chọn nhanh "Gas" → điền vào ô, nút sáng.
    await tapText(tester, 'Thêm chi phí');
    expect(find.text('Điện nước'), findsOneWidget);
    expect(find.text('Gõ tên chi phí, hoặc chọn nhanh bên dưới'), findsOneWidget);
    expect(nameFocused(tester), isTrue);
    expect(
      tester.getTopLeft(find.text('Tên chi phí *')).dy,
      lessThan(tester.getTopLeft(find.widgetWithText(ChoiceChip, 'Gas')).dy),
    );
    await tapText(tester, 'Gas');
    expect(nameText(tester), 'Gas');
    expect(chipSelected(tester, 'Gas'), isTrue);
    await typeInto(tester, 'Số tiền *', '350000');
    await tapText(tester, 'Lưu');
    expect(find.text('Chi phí khác · tổng 350.000 đ'), findsOneWidget);
    expect(find.text('Gas'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Sửa: bấm dòng → đổi số tiền.
    await tapText(tester, 'Gas');
    expect(find.text('Sửa chi phí'), findsOneWidget);
    await typeInto(tester, 'Số tiền *', '400000');
    await tapText(tester, 'Lưu');
    expect(find.text('Chi phí khác · tổng 400.000 đ'), findsOneWidget);

    // Tự gõ tên MỚI (không có trong gợi ý): chọn "Củi" rồi "Khác…" → ô trống + focus → gõ "Thuê nồi".
    await tapText(tester, 'Thêm chi phí');
    await tapText(tester, 'Củi');
    await tapText(tester, 'Khác…');
    expect(nameText(tester), '');
    expect(nameFocused(tester), isTrue);
    await typeInto(tester, 'Tên chi phí *', 'Thuê nồi hấp');
    expect(chipSelected(tester, 'Khác…'), isTrue);
    expect(chipSelected(tester, 'Củi'), isFalse);
    // Số tiền 0 → chặn, bảng vẫn mở.
    await typeInto(tester, 'Số tiền *', '0');
    await tapText(tester, 'Lưu');
    expect(find.text('Tên chi phí *'), findsOneWidget);
    await typeInto(tester, 'Số tiền *', '50000');
    await tapText(tester, 'Lưu');
    expect(find.text('Thuê nồi hấp'), findsOneWidget);
    expect(find.text('Chi phí khác · tổng 450.000 đ'), findsOneWidget);
    final inA = await tester.runAsync(() => const ExpenseRepository().loadByBatch(batchA));
    expect(inA!.map((e) => e.name), contains('Thuê nồi hấp'));

    // Chia cho nhiều đợt: Củi 300.000 đ cho Đợt Tết (100 bánh) + Đợt Rằm (Hoàn thành, 50 bánh).
    await tapText(tester, 'Chia cho nhiều đợt');
    await tapText(tester, 'Củi');
    await typeInto(tester, 'Tổng tiền *', '300000');
    await tapText(tester, 'Đợt Rằm');
    expect(find.text('Mỗi đợt 1 dòng "Củi (chia 2 đợt)"'), findsOneWidget);
    expect(find.text('200.000 đ'), findsOneWidget);
    expect(find.text('100.000 đ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Lưu cho 2 đợt');
    expect(find.text('Củi (chia 2 đợt)'), findsOneWidget);
    expect(find.text('Chi phí khác · tổng 650.000 đ'), findsOneWidget);
    final inB = await tester.runAsync(() => const ExpenseRepository().loadByBatch(batchB));
    expect(inB!.map((e) => (e.name, e.amount)), [('Củi (chia 2 đợt)', 100000)]);

    // Tên đã dùng hiện trong nút chọn nhanh (không lặp hậu tố chia).
    await tapText(tester, 'Gas');
    expect(find.text('Củi'), findsOneWidget);
    // Xóa (có xác nhận).
    await tapText(tester, 'Xóa chi phí');
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await settle(tester);
    expect(find.text('Chi phí khác · tổng 250.000 đ'), findsOneWidget);

    // Mục có ở mọi trạng thái đợt (Nấu bánh, Đang giao, Hoàn thành).
    for (final s in [BatchStatus.cooking, BatchStatus.delivering, BatchStatus.completed]) {
      await tester.runAsync(() => const BatchRepository().setStatus(batchA, s));
      await settle(tester);
      expect(find.text('Chi phí khác · tổng 250.000 đ'), findsOneWidget, reason: '$s');
      expect(tester.takeException(), isNull);
    }
  });
}

Finder _nameEditable() =>
    find.descendant(of: find.widgetWithText(TextFormField, 'Tên chi phí *'), matching: find.byType(EditableText));

String nameText(WidgetTester tester) => tester.widget<EditableText>(_nameEditable()).controller.text;

bool nameFocused(WidgetTester tester) => tester.widget<EditableText>(_nameEditable()).focusNode.hasFocus;

bool chipSelected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
