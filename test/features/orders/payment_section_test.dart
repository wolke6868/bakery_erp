// Test GIỮ LẠI (rà soát lỗi 3.6c): mục "Thanh toán" – khi trả đủ, nút "Ghi nhận thanh toán"
// biến mất làm dời vị trí danh sách lần trả; danh sách vẫn phải hiện, không lỗi
// "Stream has already been listened to".
import 'dart:io';

import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/data/payment_repository.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/orders/models/payment.dart';
import 'package:bakery_erp/features/orders/widgets/payment_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('trả đủ → nút Ghi nhận biến mất → danh sách lần trả vẫn hiện', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String orderId;
    late Order order;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_payment_section_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      orderId = await const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          lines: [LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 100000, unitPrice: 100000, quantity: 3)],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      order = (await const OrderRepository().loadOne(orderId))!;
    });
    final auth = AuthRepository(GoTrueClient(url: 'http://localhost', autoRefreshToken: false));

    // Màn cha dựng lại PaymentSection với đơn mới nhất (giống chi tiết đơn).
    late StateSetter setOuter;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return SingleChildScrollView(child: PaymentSection(order: order, auth: auth));
            },
          ),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('Ghi nhận thanh toán'), findsOneWidget);
    expect(find.text('Chưa có lần trả nào.'), findsOneWidget);

    await tester.runAsync(() async {
      await const PaymentRepository().save(
        orderId: orderId,
        amount: 300000,
        method: PaymentMethod.cash,
        paidAtUtc: DateTime.utc(2026, 11, 3, 3),
        userId: 'u1',
        userName: 'Thảo',
      );
      order = (await const OrderRepository().loadOne(orderId))!;
    });
    setOuter(() {});
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Ghi nhận thanh toán'), findsNothing); // đã trả đủ
    expect(find.text('300.000 đ · Tiền mặt'), findsOneWidget);
  });
}
