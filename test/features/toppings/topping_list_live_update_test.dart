// Test GIỮ LẠI: danh sách Topping phải tự cập nhật số nguyên liệu khi công thức
// (topping_ingredients) thay đổi. Dùng database PowerSync thật trên máy (không kết nối
// server) + màn ToppingsScreen thật + phiên đăng nhập giả lập.
import 'dart:convert';
import 'dart:io';

import 'package:bakery_erp/core/data/app_database.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/features/stores/data/store_session.dart';
import 'package:bakery_erp/features/toppings/screens/toppings_screen.dart';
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

void main() {
  testWidgets('danh sách Topping tự đổi "Chỉ cộng tiền" ↔ "1 nguyên liệu"', (tester) async {
    late StoreSession session;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('bakery_topping_test');
      appDb = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
      await appDb.initialize();
      await appDb.execute(
        "INSERT INTO store_members (id, store_id, user_id, display_name, store_name, role, status) "
        "VALUES ('m1', 's1', 'u1', 'A', 'Tiệm', 'owner', 'approved')",
      );
      await appDb.execute("INSERT INTO stores (id, name, code) VALUES ('s1', 'Tiệm', 'ABCDEF')");
      await appDb.execute(
        "INSERT INTO toppings (id, store_id, name, price, is_active) VALUES ('t1', 's1', 'Trứng muối', 10000, 1)",
      );
      // Topping của cửa hàng khác có công thức – không được tính lẫn.
      await appDb.execute(
        "INSERT INTO toppings (id, store_id, name, price, is_active) VALUES ('t2', 's2', 'Khác', 5000, 1)",
      );
      await appDb.execute(
        "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
        "VALUES ('i1', 's1', 'Trứng muối', 'raw', 'quả', 'quả', 1, 1)",
      );
      await appDb.execute(
        "INSERT INTO topping_ingredients (id, store_id, topping_id, ingredient_id, quantity) "
        "VALUES ('x1', 's2', 't2', 'i1', 1)",
      );

      final auth = GoTrueClient(url: 'http://localhost', autoRefreshToken: false);
      await auth.setInitialSession(jsonEncode({
        'access_token': 'x',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': 'u1',
          'aud': 'authenticated',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }));
      session = StoreSession(auth);
      for (var i = 0; i < 50 && session.current == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    expect(session.current?.storeId, 's1');

    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: ToppingsScreen(session: session)));
    await settle(tester);
    expect(find.text('+ 10.000 đ · Chỉ cộng tiền'), findsOneWidget);
    expect(find.text('Khác'), findsNothing); // không lẫn cửa hàng khác

    // Thêm 1 dòng công thức → danh sách tự đổi, không cần mở lại màn.
    await tester.runAsync(() => appDb.execute(
          "INSERT INTO topping_ingredients (id, store_id, topping_id, ingredient_id, quantity) "
          "VALUES ('l1', 's1', 't1', 'i1', 1)",
        ));
    await settle(tester);
    expect(find.text('+ 10.000 đ · 1 nguyên liệu'), findsOneWidget);

    // Xóa dòng → quay lại "Chỉ cộng tiền".
    await tester.runAsync(() => appDb.execute("DELETE FROM topping_ingredients WHERE id = 'l1'"));
    await settle(tester);
    expect(find.text('+ 10.000 đ · Chỉ cộng tiền'), findsOneWidget);

    session.dispose();
    await tester.runAsync(() => appDb.close());
  });
}
