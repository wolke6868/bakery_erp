// Test GIỮ LẠI: chế độ nấu bánh trong chi tiết đợt (bước 4.1) – màn thật + database PowerSync thật
// ở 390px, chữ 130%: bảng Bánh cần nấu + Đã nấu / Còn thiếu (Dư), tiến độ, ghi / sửa / xóa lượt,
// topping + nguyên liệu + danh sách đơn thu gọn, ẩn thanh toán; đợt Đang giao hiện trong
// "Xem thông tin nấu"; đợt Lên đơn không có phần nấu.
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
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
  testWidgets('nấu bánh: bảng Đã nấu / Còn thiếu, ghi / sửa / xóa lượt, bố cục thu gọn', (tester) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchId;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_cooking_mode_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      await appDb.execute(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('dau', 's1', 'Bánh tét nhân đậu', 1000, 1)",
      );
      await appDb.execute(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('chuoi', 's1', 'Bánh tét nhân chuối', 1000, 1)",
      );
      batchId = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Tết');
      await const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          batchId: batchId,
          lines: [
            LineDraft(
              productId: 'dau',
              productName: 'Bánh tét nhân đậu',
              listPrice: 1000,
              unitPrice: 1000,
              quantity: 100,
            ),
            LineDraft(
              productId: 'chuoi',
              productName: 'Bánh tét nhân chuối',
              listPrice: 1000,
              unitPrice: 1000,
              quantity: 30,
            ),
          ],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 4000), textScaler: TextScaler.linear(1.3)),
          child: BatchDetailScreen(
            batchId: batchId,
            auth: AuthRepository(GoTrueClient(url: 'http://localhost', autoRefreshToken: false)),
          ),
        ),
      ),
    );
    await settle(tester);

    // Đợt Lên đơn: bố cục cũ, không có phần nấu.
    expect(find.text('Ghi số đã nấu'), findsNothing);
    expect(find.text('Tổng tiền đơn hợp lệ'), findsOneWidget);

    await tester.runAsync(() => const BatchRepository().setStatus(batchId, BatchStatus.cooking));
    await settle(tester);
    expect(tester.takeException(), isNull);
    // Chế độ nấu: chưa có lượt → ẩn cột Đã nấu / Còn thiếu, có dòng nhắc; ẩn thanh toán; thu gọn.
    expect(find.text('Chưa ghi số đã nấu (không bắt buộc)'), findsOneWidget);
    expect(find.text('Còn thiếu'), findsNothing);
    expect(find.text('Tổng tiền đơn hợp lệ'), findsNothing);
    expect(find.text('Xem đơn hàng'), findsOneWidget); // nút khung thu gọn, số đơn ở ô tròn
    expect(find.descendant(of: find.byKey(const ValueKey('cooking_orders')), matching: find.text('1')), findsOneWidget);
    expect(find.text('Nguyên liệu dự kiến'), findsOneWidget); // tiêu đề mục thu gọn
    expect(find.text('Chị Lan'), findsNothing); // danh sách đơn đang thu gọn

    // Ghi lượt 1: 50 nhân đậu, 35 nhân chuối (dư 5).
    await tapText(tester, 'Ghi số đã nấu');
    expect(find.text('còn thiếu 100'), findsOneWidget); // gợi ý mờ
    await typeInto(tester, 'Bánh tét nhân đậu', '50');
    await typeInto(tester, 'Bánh tét nhân chuối', '35');
    await tapText(tester, 'Lưu');
    expect(tester.takeException(), isNull);
    expect(find.text('Đã nấu ~80/130 bánh'), findsOneWidget); // dư nhân chuối không bù nhân đậu
    expect(find.text('Còn thiếu'), findsOneWidget);
    expect(find.text('Dư 5'), findsOneWidget);
    expect(find.text('50'), findsWidgets);
    expect(find.textContaining('Lượt 1 – '), findsOneWidget);

    // Lượt rỗng bị chặn.
    await tapText(tester, 'Ghi số đã nấu');
    await tapText(tester, 'Lưu');
    expect(find.text('Nhập ít nhất 1 loại bánh có số lượng lớn hơn 0'), findsOneWidget);
    await tester.tap(find.byType(CloseButton)); // form mở dạng toàn màn hình → nút ✕
    await settle(tester);

    // Sửa lượt 1 → 100 nhân đậu, 30 nhân chuối: đủ hết.
    await tapText(tester, find.textContaining('Lượt 1 – ').evaluate().map((e) => (e.widget as Text).data!).first);
    await typeInto(tester, 'Bánh tét nhân đậu', '100');
    await typeInto(tester, 'Bánh tét nhân chuối', '30');
    await tapText(tester, 'Lưu');
    expect(find.text('Đã nấu ~130/130 bánh'), findsOneWidget);
    expect(find.text('Dư 5'), findsNothing);

    // Đợt Đang giao: thông tin nấu (có Đã nấu / Còn thiếu + lượt) nằm trong "Xem thông tin nấu".
    await tester.runAsync(() => const BatchRepository().setStatus(batchId, BatchStatus.delivering));
    await settle(tester);
    expect(find.text('Xem thông tin nấu'), findsOneWidget);
    await tapText(tester, 'Xem thông tin nấu');
    expect(find.text('Đã nấu ~130/130 bánh'), findsOneWidget);
    expect(find.textContaining('Lượt 1 – '), findsOneWidget);

    // Quay lại Nấu bánh → xóa lượt → về trạng thái chưa ghi.
    await tester.runAsync(() => const BatchRepository().setStatus(batchId, BatchStatus.cooking));
    await settle(tester);
    await tapText(tester, find.textContaining('Lượt 1 – ').evaluate().map((e) => (e.widget as Text).data!).first);
    await tapText(tester, 'Xóa lượt này');
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await settle(tester);
    expect(find.text('Chưa ghi số đã nấu (không bắt buộc)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
