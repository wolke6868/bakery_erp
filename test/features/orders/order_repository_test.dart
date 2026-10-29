// Test GIỮ LẠI: lưu / sửa đơn hàng trên database PowerSync thật (không kết nối server).
import 'dart:io';
import 'dart:math';

import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/orders/data/order_code.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late OrderRepository repo;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_order_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    repo = OrderRepository(db: db);
    await db.execute("INSERT INTO customers (id, store_id, name, phone, address, is_active) "
        "VALUES ('c1', 's1', 'Chị Lan', '0912345678', '12 Lê Lợi', 1)");
    await db.execute("INSERT INTO products (id, store_id, name, price, is_active) VALUES ('p1', 's1', 'Bánh tét', 150000, 1)");
    await db.execute("INSERT INTO products (id, store_id, name, price, is_active) VALUES ('p2', 's1', 'Bánh ú', 30000, 1)");
    await db.execute("INSERT INTO toppings (id, store_id, name, price, is_active) VALUES ('t1', 's1', 'Trứng muối', 10000, 1)");
  });

  tearDown(() => db.close());

  OrderDraft newDraft() => OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan', address: '12 Lê Lợi'),
        method: DeliveryMethod.delivery,
        address: '12 Lê Lợi',
        shipper: 'Anh Tư',
        dueDate: DateTime(2026, 10, 25),
        dueTime: '14:30',
        note: 'Gọi trước',
        lines: [
          LineDraft(
            productId: 'p1',
            productName: 'Bánh tét',
            listPrice: 150000,
            unitPrice: 150000,
            quantity: 2,
            toppings: [ToppingDraft(toppingId: 't1', name: 'Trứng muối', unitPrice: 10000, portions: 2)],
          ),
        ],
      );

  test('tạo đơn mới: mã, trạng thái, người tạo, ảnh chụp tên + giá, tổng tiền', () async {
    final id = await repo.save(newDraft(), storeId: 's1', userId: 'u1', userName: 'Thảo');
    final order = (await repo.loadOne(id))!;
    expect(order.code, matches(RegExp(r'^DH-\d{6}-[A-Z2-9]{3}$')));
    expect(order.status, OrderStatus.newOrder);
    expect(order.customerName, 'Chị Lan');
    expect(order.dueText, 'Chủ Nhật, 25/10 – 14:30');
    expect(order.items.single.productName, 'Bánh tét');
    expect(order.items.single.toppings.single.toppingName, 'Trứng muối');
    expect(order.total, 2 * (150000 + 10000 * 2));
    final row = await db.get('SELECT * FROM orders WHERE id = ?', [id]);
    expect(row['created_by'], 'u1');
    expect(row['created_by_name'], 'Thảo');
    expect(row['shipper_name'], 'Anh Tư');
    expect(row['is_late_addition'], 0);

    // Đổi bảng giá SAU khi tạo đơn → đơn cũ vẫn giữ giá đã lưu.
    await db.execute("UPDATE products SET price = 999000 WHERE id = 'p1'");
    expect((await repo.loadOne(id))!.total, 340000);
  });

  test('khách tới lấy: không lưu địa chỉ / người giao; không có giờ thì không lưu giờ', () async {
    final draft = newDraft()
      ..method = DeliveryMethod.pickup
      ..dueDate = null;
    final id = await repo.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
    final row = await db.get('SELECT * FROM orders WHERE id = ?', [id]);
    expect(row['delivery_address'], isNull);
    expect(row['shipper_name'], isNull);
    expect(row['due_date'], isNull);
    expect(row['due_time'], isNull);
  });

  test('sửa đơn: dòng cũ giữ giá đã lưu, sửa số lượng / topping, xóa dòng, thêm dòng mới', () async {
    final id = await repo.save(newDraft(), storeId: 's1', userId: 'u1', userName: 'Thảo');
    await db.execute("UPDATE products SET price = 200000 WHERE id = 'p1'");

    final draft = (await repo.loadDraft(id))!;
    final old = draft.lines.single;
    expect(old.unitPrice, 150000); // giữ giá đã lưu
    expect(old.listPrice, 200000); // giá bảng giá hiện tại
    expect(old.isCustomPrice, isTrue);
    old.quantity = 3;
    old.toppings.single.portions = 1;
    draft.lines.add(LineDraft(productId: 'p2', productName: 'Bánh ú', listPrice: 30000, unitPrice: 30000, quantity: 10));
    await repo.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');

    var order = (await repo.loadOne(id))!;
    expect(order.items, hasLength(2));
    expect(order.total, 3 * (150000 + 10000) + 10 * 30000);

    // Xóa dòng bánh tét (và topping của nó).
    final draft2 = (await repo.loadDraft(id))!;
    draft2.lines.removeWhere((l) => l.productId == 'p1');
    await repo.save(draft2, storeId: 's1', userId: 'u1', userName: 'Thảo');
    order = (await repo.loadOne(id))!;
    expect(order.items.single.productName, 'Bánh ú');
    expect((await db.getAll('SELECT * FROM order_item_toppings')), isEmpty);
  });

  test('bánh / topping đã ngừng dùng vẫn hiện trong dòng cũ', () async {
    final id = await repo.save(newDraft(), storeId: 's1', userId: 'u1', userName: 'Thảo');
    await db.execute("UPDATE products SET is_active = 0 WHERE id = 'p1'");
    await db.execute("UPDATE toppings SET is_active = 0 WHERE id = 't1'");
    final draft = (await repo.loadDraft(id))!;
    expect(draft.lines.single.productName, 'Bánh tét');
    expect(draft.lines.single.productActive, isFalse);
    expect(draft.lines.single.toppings.single.active, isFalse);
  });

  test('đơn Đã giao / Hủy: không sửa được', () async {
    final id = await repo.save(newDraft(), storeId: 's1', userId: 'u1', userName: 'Thảo');
    final draft = (await repo.loadDraft(id))!;
    await db.execute("UPDATE orders SET status = 'delivered' WHERE id = ?", [id]);
    expect(
      () => repo.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo'),
      throwsA(isA<StateError>()),
    );
  });

  test('đơn thiếu khách hoặc không có dòng bánh: không lưu', () async {
    final noCustomer = newDraft()..customer = null;
    expect(() => repo.save(noCustomer, storeId: 's1', userId: 'u1', userName: 'Thảo'), throwsA(isA<StateError>()));
    final noLines = newDraft()..lines.clear();
    expect(() => repo.save(noLines, storeId: 's1', userId: 'u1', userName: 'Thảo'), throwsA(isA<StateError>()));
  });

  test('mã đơn theo ngày giờ Việt Nam', () {
    // 17:30 UTC ngày 24/10 = 00:30 ngày 25/10 giờ Việt Nam.
    final code = generateOrderCode(utcNow: DateTime.utc(2026, 10, 24, 17, 30), random: Random(1));
    expect(code, startsWith('DH-261025-'));
    expect(code.substring(10).split('').every(orderCodeAlphabet.contains), isTrue);
  });
}
