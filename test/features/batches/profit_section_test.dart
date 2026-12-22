// Test GIỮ LẠI: mục "Lời / lỗ" trong chi tiết đợt (bước 5.3) – màn thật + database PowerSync thật
// ở 390px, chữ 130%: ví dụ bánh tét (90 chính + 10 đặt thêm), bảng 3 cột, Tạm tính, hao hụt từng
// nguyên liệu, giá vốn mỗi bánh; đợt Hoàn thành → mở sẵn, hết "Tạm tính". Thẻ đợt Hoàn thành ở tab
// Đợt bánh hiện "Lời X đ" (ProfitRepository.loadCompletedProfits).
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/auth/data/auth_repository.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/batches/data/expense_repository.dart';
import 'package:bakery_erp/features/batches/data/profit_repository.dart';
import 'package:bakery_erp/features/batches/screens/batch_detail_screen.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/purchases/data/purchase_repository.dart';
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

void main() {
  testWidgets('lời / lỗ: ví dụ bánh tét, Tạm tính, hao hụt, giá vốn mỗi bánh, Hoàn thành mở sẵn', (tester) async {
    tester.view.physicalSize = const Size(390, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late String batchId;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_profit_section_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      Future<void> sql(String s) => appDb.execute(s);
      await sql("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
      for (final (id, name, kind, base, unit, factor, pinned) in [
        ('nep', 'Gạo nếp', 'raw', 'g', 'kg', 1000, 1),
        ('dua', 'Nước cốt dừa', 'raw', 'ml', 'lít', 1000, 0),
        ('muoi', 'Muối', 'raw', 'g', 'kg', 1000, 0),
        ('la', 'Lá chuối', 'packaging', 'lá', 'bó', 50, 0),
        ('day', 'Dây lạt', 'packaging', 'sợi', 'cuộn', 100, 0),
      ]) {
        await sql(
          'INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_pinned, is_active) '
          "VALUES ('$id', 's1', '$name', '$kind', '$base', '$unit', $factor, $pinned, 1)",
        );
      }
      await sql(
        'INSERT INTO ingredients (id, store_id, name, kind, base_unit, batch_yield, is_active) '
        "VALUES ('nepxao', 's1', 'Nếp xào', 'semi', 'g', 500, 1)",
      );
      for (final (id, comp, q) in [('s1c', 'nep', 500), ('s2c', 'dua', 200), ('s3c', 'muoi', 5)]) {
        await sql(
          'INSERT INTO semi_components (id, store_id, semi_id, component_id, quantity) '
          "VALUES ('$id', 's1', 'nepxao', '$comp', $q)",
        );
      }
      await sql(
        "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('tet', 's1', 'Bánh tét nhân đậu', 150000, 1)",
      );
      for (final (id, ing, q) in [('r1', 'nepxao', 500), ('r2', 'la', 4), ('r3', 'day', 2)]) {
        await sql(
          'INSERT INTO product_ingredients (id, store_id, product_id, ingredient_id, quantity) '
          "VALUES ('$id', 's1', 'tet', '$ing', $q)",
        );
      }
      batchId = await const BatchRepository().insert(storeId: 's1', name: 'Đợt Tết');
      Future<void> addOrder(int qty) => const OrderRepository().save(
        OrderDraft(
          customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
          batchId: batchId,
          lines: [
            LineDraft(
              productId: 'tet',
              productName: 'Bánh tét nhân đậu',
              listPrice: 150000,
              unitPrice: 150000,
              quantity: qty,
            ),
          ],
        ),
        storeId: 's1',
        userId: 'u1',
        userName: 'Thảo',
      );
      await addOrder(90);
      await const BatchRepository().setStatus(batchId, BatchStatus.cooking);
      await addOrder(10); // đơn đặt thêm
      final p = await const PurchaseRepository().create(storeId: 's1', batchIds: [batchId]);
      for (final (ing, qty, price) in [
        ('nep', 60.0, 1000000),
        ('dua', 20.0, 900000),
        ('muoi', 1.0, 10000),
        ('la', 8.0, 400000),
        ('day', 2.0, 100000),
      ]) {
        await const PurchaseRepository().saveItem(purchaseId: p, ingredientId: ing, quantity: qty, totalPrice: price);
      }
      await const ExpenseRepository().insert(storeId: 's1', batchId: batchId, name: 'Gas', amount: 1000000);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 5000), textScaler: TextScaler.linear(1.3)),
          child: BatchDetailScreen(
            batchId: batchId,
            auth: AuthRepository(GoTrueClient(url: 'http://localhost', autoRefreshToken: false)),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);

    // Đợt Nấu bánh: mục thu gọn, tiêu đề có số lời.
    const title = 'Lời / lỗ · Lời 11.590.000 đ';
    expect(find.text(title), findsOneWidget);
    expect(find.text('Tạm tính – đợt chưa Hoàn thành'), findsNothing);
    await tapText(tester, title);
    expect(find.text('Tạm tính – đợt chưa Hoàn thành'), findsOneWidget);
    for (final v in ['13.500.000', '1.500.000', '15.000.000', '2.169.000', '241.000', '2.410.000']) {
      expect(find.text(v), findsWidgets, reason: v);
    }
    for (final v in ['900.000', '100.000', '1.000.000', '10.431.000', '1.159.000', '11.590.000']) {
      expect(find.text(v), findsWidgets, reason: v);
    }
    expect(find.text('Giá vốn theo công thức'), findsOneWidget);
    expect(find.text('2.238.333 đ'), findsOneWidget);
    expect(find.text('+171.667 đ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Hao hụt từng nguyên liệu: nếp (ghim) đứng đầu, dư 10 kg = +166.667 đ.
    await tapText(tester, 'Hao hụt từng nguyên liệu');
    expect(find.text('Gạo nếp\n16.667 đ/kg'), findsOneWidget);
    expect(find.byIcon(Icons.push_pin), findsOneWidget); // ghim = biểu tượng Material, không emoji
    expect(find.text('50 kg'), findsOneWidget);
    expect(find.text('60 kg'), findsOneWidget);
    expect(find.text('+166.667'), findsOneWidget);
    expect(find.text('+5.000'), findsOneWidget); // muối dư 500 g
    expect(
      tester.getTopLeft(find.text('Gạo nếp\n16.667 đ/kg')).dy,
      lessThan(tester.getTopLeft(find.textContaining('Dây lạt\n')).dy),
    );

    // Giá vốn mỗi bánh ≈ 22.383 đ → lãi gộp 127.617 đ (85,1%).
    await tapText(tester, 'Giá vốn mỗi bánh');
    expect(find.text('22.383'), findsOneWidget);
    expect(find.text('127.617\n85,1%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Hoàn thành → mục mở sẵn ở trên cùng, không còn "Tạm tính".
    await tester.runAsync(() => const BatchRepository().setStatus(batchId, BatchStatus.completed));
    await settle(tester);
    expect(find.text('Tạm tính – đợt chưa Hoàn thành'), findsNothing);
    expect(find.text('+171.667 đ'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(title)).dy,
      lessThan(tester.getTopLeft(find.text('Chi phí khác · tổng 1.000.000 đ')).dy),
    );
    expect(tester.takeException(), isNull);

    // Thẻ đợt Hoàn thành: lời / lỗ.
    final profits = await tester.runAsync(() => const ProfitRepository().loadCompletedProfits('s1'));
    expect(profits, {batchId: 11590000});

    // Gửi tổng kết đợt (bước 6.2): đợt Hoàn thành tick sẵn 1, 5, 6; tick thêm "Tiến độ giao".
    await tapText(tester, 'Gửi tổng kết đợt');
    String preview() => tester.widget<SelectableText>(find.byKey(const ValueKey('share_preview_text'))).data!;
    expect(preview(), startsWith('TỔNG KẾT ĐỢT: Đợt Tết (Hoàn thành)\n'));
    expect(preview(), contains('ĐƠN HÀNG\n- 2 đơn hợp lệ · 100 bánh\n- Bánh tét nhân đậu: 100 (đặt thêm 10)\n'));
    expect(preview(), contains('TIỀN\n- Doanh thu: 15.000.000 đ\n- Đã thu: 0 đ\n- Còn phải thu: 15.000.000 đ\n'));
    expect(
      preview(),
      contains('LỜI / LỖ\n- Lời: 11.590.000 đ\n- Tiền đi chợ: 2.410.000 đ\n- Chi phí khác: 1.000.000 đ\n'),
    );
    expect(preview(), isNot(contains('GIAO HÀNG')));
    await tapText(tester, 'Tiến độ giao');
    expect(preview(), contains('GIAO HÀNG\n- Đã giao 0/2 đơn\n'));
    expect(find.text('Chia sẻ'), findsOneWidget);
    expect(find.text('Sao chép'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
