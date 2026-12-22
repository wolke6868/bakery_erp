// Test GIỮ LẠI: màn Báo cáo tháng (bước 6.1) – màn thật + database PowerSync thật ở 390px, chữ 130%:
// tháng của đợt (ngày giao dự kiến / ngày Hoàn thành giờ VN), thẻ tổng + so với tháng trước, Tạm tính,
// các đợt, bánh bán chạy, chi phí, Chưa xác định tháng, đổi tháng (‹ ›, chọn tháng, bảng 12 tháng).
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/batches/data/expense_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/purchases/data/purchase_repository.dart';
import 'package:bakery_erp/features/reports/screens/report_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  testWidgets('báo cáo tháng: tổng, so tháng trước, đợt, bánh bán chạy, chi phí, đổi tháng', (tester) async {
    tester.view.physicalSize = const Size(390, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_report_screen_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      await appDb.execute(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('tet', 's1', 'Bánh tét', 150000, 1)",
      );
      await appDb.execute(
        'INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) '
        "VALUES ('nep', 's1', 'Gạo nếp', 'raw', 'g', 'kg', 1000, 1)",
      );
      const batches = BatchRepository();
      Future<void> addOrder(String batchId, int qty) => const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          batchId: batchId,
          lines: [
            LineDraft(productId: 'tet', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000, quantity: qty),
          ],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      // Tháng 2: A (ngày giao 10/2, đang Nấu bánh → Tạm tính) + B (không ngày giao, Hoàn thành 1/2 00:30 giờ VN).
      final a = await batches.insert(storeId: 's1', name: 'Đợt A', expectedDate: DateTime(2026, 2, 10));
      await addOrder(a, 10);
      await batches.setStatus(a, BatchStatus.cooking);
      final p = await const PurchaseRepository().create(storeId: 's1', batchIds: [a]);
      await const PurchaseRepository().saveItem(purchaseId: p, ingredientId: 'nep', quantity: 10, totalPrice: 200000);
      await const ExpenseRepository().insert(storeId: 's1', batchId: a, name: 'Gas', amount: 100000);
      final b = await batches.insert(storeId: 's1', name: 'Đợt B');
      await addOrder(b, 5);
      await batches.setStatus(b, BatchStatus.completed, nowUtc: DateTime.utc(2026, 1, 31, 17, 30));
      // Tháng 1: D (ngày giao 15/1).
      final d = await batches.insert(storeId: 's1', name: 'Đợt D', expectedDate: DateTime(2026, 1, 15));
      await addOrder(d, 6);
      // Chưa xác định tháng: C.
      await batches.insert(storeId: 's1', name: 'Đợt C');
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 5000), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: ReportView(storeId: 's1', nowUtc: DateTime.utc(2026, 2, 15)),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);

    // Tháng 2: doanh thu 1.500.000 + 750.000; lời = 2.250.000 − 200.000 − 100.000.
    expect(find.text('Tháng 2/2026'), findsOneWidget);
    expect(find.text('Tạm tính: 1 đợt chưa hoàn thành'), findsOneWidget);
    expect(find.text('2.250.000 đ'), findsNWidgets(2)); // doanh thu + còn phải thu (chưa thu)
    expect(find.text('Lời 1.950.000 đ'), findsOneWidget);
    // So với tháng 1 (900.000): doanh thu +150%, lời +116,7%.
    expect(find.text('▲ 150% so với tháng trước'), findsOneWidget);
    expect(find.text('▲ 116,7% so với tháng trước'), findsOneWidget);
    expect(find.text('2 đợt · 2 đơn hợp lệ · 15 bánh'), findsOneWidget);
    // Các đợt: B (không ngày) xếp sau A theo ngày Hoàn thành 1/2 → B (1/2) trước A (10/2).
    expect(find.text('Đợt A'), findsOneWidget);
    expect(find.text('Đợt B'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Đợt B')).dy, lessThan(tester.getTopLeft(find.text('Đợt A')).dy));
    expect(find.text('1.200.000'), findsOneWidget); // lời đợt A
    // Bánh bán chạy + chi phí.
    expect(find.text('15'), findsOneWidget);
    expect(find.text('200.000'), findsOneWidget); // tiền đi chợ
    expect(find.text('100.000'), findsOneWidget); // chi phí khác
    // Chưa xác định tháng.
    expect(find.text('Chưa xác định tháng (1)'), findsOneWidget);
    expect(find.text('Đợt C'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // ‹ → tháng 1: chỉ đợt D, không có tháng trước → không so sánh.
    await tester.tap(find.byTooltip('Tháng trước'));
    await settle(tester);
    expect(find.text('Tháng 1/2026'), findsOneWidget);
    expect(find.text('900.000 đ'), findsNWidgets(2));
    expect(find.textContaining('so với tháng trước'), findsNothing);
    expect(find.text('Tạm tính: 1 đợt chưa hoàn thành'), findsOneWidget);

    // Chọn tháng: bấm giữa → Th 3 → tháng trống.
    await tapText(tester, 'Tháng 1/2026');
    await tapText(tester, 'Th 3');
    expect(find.text('Tháng 3/2026'), findsOneWidget);
    expect(find.text('Không có đợt nào trong Tháng 3/2026.'), findsOneWidget);

    // 12 tháng gần nhất: bấm 2/2026 → về tháng 2.
    await tapText(tester, '12 tháng gần nhất');
    expect(find.text('1/2026'), findsOneWidget);
    await tapText(tester, '2/2026');
    expect(find.text('Tháng 2/2026'), findsOneWidget);
    expect(find.text('Lời 1.950.000 đ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Gửi báo cáo tháng (bước 6.2): xem trước + Sao chép.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await tapText(tester, 'Gửi báo cáo tháng');
    final preview = tester.widget<SelectableText>(find.byKey(const ValueKey('share_preview_text'))).data!;
    expect(preview, startsWith('BÁO CÁO THÁNG 2/2026 (tạm tính: 1 đợt chưa hoàn thành)\n'));
    expect(preview, contains('- Doanh thu: 2.250.000 đ (tăng 150% so với tháng trước)\n'));
    expect(preview, contains('CÁC ĐỢT\n- Đợt B: lời 750.000 đ\n- Đợt A: lời 1.200.000 đ (tạm tính)\n'));
    expect(preview, contains('BÁNH BÁN CHẠY\n1. Bánh tét: 15 bánh · 2.250.000 đ\n'));
    await tapText(tester, 'Sao chép');
    expect(copied, preview);
    expect(find.text('Đã sao chép – dán vào Zalo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
