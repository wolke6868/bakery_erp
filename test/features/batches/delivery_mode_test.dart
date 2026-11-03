// Test GIỮ LẠI: chế độ giao bánh trong chi tiết đợt (bước 3.6d) – màn thật + database PowerSync
// thật: tiến độ, 2 tab, gom thẻ theo khách, "Thu đủ tất cả" (nhiều đơn), "Đã giao" nhiều đơn
// cùng lúc, hoàn tác; ẩn thông tin nấu; đợt Hoàn thành chỉ xem; không tràn ở 390px chữ 130%.
import 'dart:convert';
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/core/calc/order_status_flow.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/batches/screens/batch_detail_screen.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> settle(WidgetTester tester) async {
  // Dữ liệu thật + bộ hẹn giờ của PowerSync chạy ngoài đồng hồ giả của test → chờ đủ lâu.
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
  testWidgets('giao bánh: tiến độ, tab, thẻ theo khách, thu đủ tất cả, giao nhiều đơn, hoàn tác', (tester) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchId;
    late AuthRepository auth;
    final orders = const OrderRepository();
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_delivery_mode_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute(
        "INSERT INTO customers (id, store_id, name, phone, address, is_active) "
        "VALUES ('lan', 's1', 'Chị Lan', '0912345678', '12 Lê Lợi', 1)",
      );
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('hoa', 's1', 'Cô Hoa', 1)");
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('mai', 's1', 'Bà Mai', 1)");
      batchId = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Tết');
      Future<String> make(String c, DeliveryMethod m, int qty, {String? note}) => orders.save(
        OrderDraft(
          customer: DraftCustomer(id: c, name: c, address: '12 Lê Lợi'),
          method: m,
          address: '12 Lê Lợi',
          batchId: batchId,
          note: note ?? '',
          lines: [LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 100000, unitPrice: 100000, quantity: qty)],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      // Chị Lan: 2 đơn giao tận nơi (gom 1 thẻ); Cô Hoa: 1 đơn tới lấy; Bà Mai: 1 đơn Hủy.
      await make('lan', DeliveryMethod.delivery, 2, note: 'Gọi trước 30 phút');
      await make('lan', DeliveryMethod.delivery, 3);
      await make('hoa', DeliveryMethod.pickup, 1);
      final mai = await make('mai', DeliveryMethod.pickup, 9);
      await orders.changeStatus(mai, OrderAction.cancel);
      await const BatchRepository().setStatus(batchId, BatchStatus.cooking);
      await const BatchRepository().setStatus(batchId, BatchStatus.delivering); // Mới → Chờ giao

      final client = GoTrueClient(url: 'http://localhost', autoRefreshToken: false);
      await client.setInitialSession(
        jsonEncode({
          'access_token': 'x',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': 'u1',
            'aud': 'authenticated',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{'display_name': 'Thảo'},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      auth = AuthRepository(client);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 4000), textScaler: TextScaler.linear(1.3)),
          child: BatchDetailScreen(batchId: batchId, auth: auth),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull); // không tràn ở 390px, chữ 130%

    // Tiến độ chỉ tính đơn hợp lệ (3 đơn, 600.000 đ); 2 tab đếm số thẻ (khách).
    expect(find.text('Đã giao 0/3 đơn · Đã thu 0 đ / 600.000 đ'), findsOneWidget);
    expect(find.text('Giao tận nơi (1)'), findsOneWidget);
    expect(find.text('Khách tới lấy (1)'), findsOneWidget);
    expect(find.text('Đơn Treo / Hủy'), findsOneWidget); // mục thu gọn, không có thẻ
    // Thẻ Chị Lan gom 2 đơn; ghi chú nổi bật; tiền còn phải thu.
    // Thứ tự 2 đơn cùng hẹn phụ thuộc mã đơn ngẫu nhiên → kiểm tra cả 2 cách.
    expect(
      find.byWidgetPredicate((w) => w is Text && (w.data == '2 Bánh tét, 3 Bánh tét' || w.data == '3 Bánh tét, 2 Bánh tét')),
      findsOneWidget,
    );
    expect(find.text('2 đơn'), findsOneWidget);
    expect(find.text('Gọi trước 30 phút'), findsOneWidget);
    expect(find.text('Còn 500.000 đ'), findsOneWidget);
    // Thông tin nấu thu gọn.
    expect(find.text('Xem thông tin nấu'), findsOneWidget);
    expect(find.text('Bánh cần nấu'), findsNothing);

    // "Thu tiền" thẻ 2 đơn → bảng liệt kê → "Thu đủ tất cả".
    await tapText(tester, 'Thu tiền');
    expect(find.text('Thu đủ tất cả (500.000 đ)'), findsOneWidget);
    await tapText(tester, 'Thu đủ tất cả (500.000 đ)');
    expect(find.text('✓ Đã trả đủ'), findsOneWidget);
    expect(find.text('Đã giao 0/3 đơn · Đã thu 500.000 đ / 600.000 đ'), findsOneWidget);

    // "Đã giao" thẻ 2 đơn (đã trả đủ → không hỏi tiền) → xác nhận chung → giao cả 2 đơn.
    await tapText(tester, 'Đã giao');
    expect(find.text('Đã giao 2 đơn của Chị Lan?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Đã giao').last);
    await settle(tester);
    expect(find.text('Đã giao 2/3 đơn · Đã thu 500.000 đ / 600.000 đ'), findsOneWidget);
    // Thẻ xuống phần "Đã giao" (nút khung thu gọn, số thẻ ở ô tròn).
    expect(find.descendant(of: find.byKey(const ValueKey('delivery_done')), matching: find.text('1')), findsOneWidget);
    final lan = (await tester.runAsync(() => orders.loadAll('s1')))!.where((o) => o.customerId == 'lan');
    expect(lan.every((o) => o.status == OrderStatus.delivered && o.deliveredAt != null), isTrue);
    expect(lan.every((o) => o.paymentStatus == PaymentStatus.paid), isTrue);

    // Hoàn tác giao.
    await tester.ensureVisible(find.byKey(const ValueKey('delivery_done')));
    await tester.tap(find.byKey(const ValueKey('delivery_done')));
    await settle(tester);
    await tapText(tester, 'Hoàn tác giao');
    await tester.tap(find.widgetWithText(FilledButton, 'Hoàn tác'));
    await settle(tester);
    expect(find.text('Đã giao 0/3 đơn · Đã thu 500.000 đ / 600.000 đ'), findsOneWidget);

    // Tab Khách tới lấy: còn nợ → "Còn X đ chưa thu" → "Vẫn giao".
    await tapText(tester, 'Khách tới lấy (1)');
    expect(find.text('Cô Hoa'), findsOneWidget);
    await tapText(tester, 'Đã giao');
    expect(find.text('Còn 100.000 đ chưa thu'), findsOneWidget);
    await tester.tap(find.text('Vẫn giao'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Đã giao').last);
    await settle(tester);
    expect(find.text('Đã giao 1/3 đơn · Đã thu 500.000 đ / 600.000 đ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Đợt Hoàn thành → chỉ xem: vẫn có bảng giao + Thu tiền, không còn "Đã giao" / "Hoàn tác".
    await tester.runAsync(() => const BatchRepository().setStatus(batchId, BatchStatus.completed));
    await settle(tester);
    expect(find.text('Đã giao 1/3 đơn · Đã thu 500.000 đ / 600.000 đ'), findsOneWidget);
    // Phần "Đã giao" đang mở sẵn (đã bấm mở ở trên) → thẻ Cô Hoa hiện ngay.
    expect(find.text('Cô Hoa'), findsOneWidget);
    expect(find.text('Hoàn tác giao'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Thu tiền'), findsOneWidget); // Cô Hoa còn nợ
  });
}
