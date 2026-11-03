// Test GIỮ LẠI (lỗi 3.6c + màu theo thanh toán): đợt mới chưa có đơn → tạo đơn ĐẦU TIÊN trong đợt → màn chi tiết đợt
// phải hiện đủ (trước đây thân màn trắng trơn khi số đơn từ 0 lên 1).
// Dùng database PowerSync thật trên máy + màn BatchDetailScreen thật.
import 'dart:io';

import 'package:bakery_erp/core/calc/order_status_flow.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/batches/screens/batch_detail_screen.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/data/payment_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/orders/models/payment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Chờ dữ liệu thật (database chạy ngoài đồng hồ giả của test) rồi dựng lại màn hình.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Đăng nhập giả (không cần mạng) – màn chi tiết đợt cần auth để thu tiền.
AuthRepository testAuth() => AuthRepository(GoTrueClient(url: 'http://localhost', autoRefreshToken: false));

void main() {
  testWidgets('đợt mới → tạo đơn đầu tiên → chi tiết đợt vẫn hiện đủ, không lỗi', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchId;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_batch_detail_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      await appDb.execute(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('p1', 's1', 'Bánh tét', 150000, 1)",
      );
      batchId = await const BatchRepository().insert(storeId: 's1', name: 'Đợt 4');
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BatchDetailScreen(batchId: batchId, auth: testAuth()),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Đơn trong đợt (0)'), findsOneWidget);

    // Tạo đơn đầu tiên trong đợt (giống "Tạo đơn trong đợt" → Lưu).
    await tester.runAsync(
      () => const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          batchId: batchId,
          lines: [
            LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000, quantity: 3),
          ],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      ),
    );
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Đơn trong đợt (1)'), findsOneWidget);
    expect(find.text('Chị Lan'), findsWidgets);
    expect(find.text('Bánh cần nấu'), findsOneWidget);
    expect(find.text('Nguyên liệu dự kiến'), findsOneWidget);
  });

  testWidgets('lọc nhanh chỉ đổi danh sách đơn (không đổi bảng tổng) + màu dòng theo thanh toán', (tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchId;
    await tester.runAsync(() async {
      // Database đã tạo ở test trước (cùng tệp) – thêm khách / đơn mới cho đợt mới.
      for (final c in ['A', 'B', 'C']) {
        await appDb.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES (?, 's1', ?, 1)", [
          'k$c',
          'Khách $c',
        ]);
      }
      batchId = await const BatchRepository().insert(storeId: 's1', name: 'Đợt 5');
      Future<String> make(String customer, int qty) => const OrderRepository().save(
        OrderDraft(
          customer: DraftCustomer(id: 'k$customer', name: 'Khách $customer'),
          batchId: batchId,
          lines: [
            LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000, quantity: qty),
          ],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      await make('A', 1);
      final b = await make('B', 2);
      final c = await make('C', 4);
      await const OrderRepository().changeStatus(b, OrderAction.toAwaiting);
      await const OrderRepository().changeStatus(c, OrderAction.hold);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BatchDetailScreen(batchId: batchId, auth: testAuth()),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Tất cả (3)'), findsOneWidget);
    expect(find.text('Mới (1)'), findsOneWidget);
    expect(find.text('Chờ giao (1)'), findsOneWidget);
    expect(find.text('Treo (1)'), findsOneWidget);
    expect(find.text('Đã giao (0)'), findsOneWidget);

    // Màu cả dòng theo THANH TOÁN: chưa ai trả → xám nhạt, số tiền = tổng đơn.
    Color? cardColor(String name) =>
        tester.widget<Card>(find.ancestor(of: find.text(name), matching: find.byType(Card)).first).color;
    for (final n in ['Khách A', 'Khách B', 'Khách C']) {
      expect(cardColor(n), Colors.grey.shade100, reason: n);
    }
    expect(find.text('300.000 đ'), findsWidgets); // đơn B chưa trả: hiện tổng đơn
    // Trạng thái đơn chỉ là nhãn nhỏ: B "Chờ giao", C "Treo"; A (Mới) không nhãn.
    expect(find.text('Chờ giao'), findsOneWidget);
    expect(find.text('Mới'), findsNothing);

    // Ghi nhận thanh toán → màu + số tiền tự đổi ngay (không mở lại màn).
    late String payA;
    late String payB;
    await tester.runAsync(() async {
      final orders = await const OrderRepository().loadAll('s1');
      String idOf(String name) => orders.firstWhere((o) => o.customerName == name).id;
      Future<String> pay(String name, int amount) => const PaymentRepository().save(
        orderId: idOf(name),
        amount: amount,
        method: PaymentMethod.cash,
        paidAtUtc: DateTime.utc(2026, 11, 3),
        userId: 'u1',
        userName: 'Thảo',
      );
      payA = await pay('Khách A', 150000); // trả đủ
      payB = await pay('Khách B', 100000); // cọc
    });
    await settle(tester);
    expect(cardColor('Khách A'), Colors.green.shade50);
    expect(find.text('✓ Đã trả đủ'), findsOneWidget);
    expect(cardColor('Khách B'), Colors.amber.shade50);
    expect(find.text('Còn 200.000 đ'), findsOneWidget);
    expect(find.text('đã cọc 100.000 đ'), findsOneWidget);

    // Xóa lần trả → màu về xám ngay.
    await tester.runAsync(() async {
      await const PaymentRepository().delete(payA);
      await const PaymentRepository().delete(payB);
    });
    await settle(tester);
    expect(cardColor('Khách A'), Colors.grey.shade100);
    expect(cardColor('Khách B'), Colors.grey.shade100);
    // Không hiện mã đơn trên dòng.
    expect(find.textContaining('DH-'), findsNothing);

    final totalBefore = find.text('450.000 đ'); // tổng đơn hợp lệ: 1 + 2 bánh × 150.000
    expect(totalBefore, findsWidgets);

    // Hàng chip cuộn ngang: cuộn tới chip trước khi bấm.
    await tester.ensureVisible(find.text('Treo (1)'));
    await tester.pump();
    await tester.tap(find.text('Treo (1)'));
    await settle(tester);
    expect(find.text('Khách C'), findsOneWidget);
    expect(find.text('Khách A'), findsNothing);
    expect(find.text('Khách B'), findsNothing);
    expect(find.text('450.000 đ'), findsWidgets); // bảng tổng KHÔNG đổi theo lọc

    // Quay lại Tất cả cho các lần mở sau.
    await tester.ensureVisible(find.text('Tất cả (3)'));
    await tester.pump();
    await tester.tap(find.text('Tất cả (3)'));
    await settle(tester);
    expect(find.text('Khách A'), findsOneWidget);
  });
}
