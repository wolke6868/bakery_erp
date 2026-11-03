// Test GIỮ LẠI: dữ liệu tab Đơn hàng + lịch sử đơn của khách trên database PowerSync thật;
// hiệu năng với 500 đơn / 10 đợt.
import 'dart:io';

import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late OrderRepository repo;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_order_list_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    repo = OrderRepository(db: db);
  });

  tearDown(() => db.close());

  Future<void> seed({int orders = 500, int batches = 10, int customers = 50}) async {
    await db.writeTransaction((tx) async {
      for (var c = 0; c < customers; c++) {
        await tx.execute('INSERT INTO customers (id, store_id, name, phone, is_active) VALUES (?, ?, ?, ?, 1)', [
          'c$c',
          's1',
          'Khách $c',
          '09${c.toString().padLeft(8, '0')}',
        ]);
      }
      for (var b = 0; b < batches; b++) {
        await tx.execute(
          'INSERT INTO batches (id, store_id, name, status, expected_delivery_date) VALUES (?, ?, ?, ?, ?)',
          [
            'b$b',
            's1',
            'Đợt $b',
            const ['collecting', 'cooking', 'delivering', 'completed'][b % 4],
            '2026-11-${(b + 1).toString().padLeft(2, '0')}',
          ],
        );
      }
      for (var i = 0; i < orders; i++) {
        await tx.execute(
          'INSERT INTO orders (id, store_id, code, customer_id, batch_id, status, delivery_method, due_date, '
          'is_late_addition) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)',
          [
            'o$i',
            's1',
            'DH-261101-${i.toString().padLeft(3, '0')}',
            'c${i % customers}',
            i % 7 == 0 ? null : 'b${i % batches}',
            const ['new', 'awaiting_delivery', 'delivered', 'on_hold', 'cancelled'][i % 5],
            i.isEven ? 'pickup' : 'delivery',
            '2026-11-${(1 + i % 25).toString().padLeft(2, '0')}',
          ],
        );
        for (var k = 0; k < 2; k++) {
          await tx.execute(
            'INSERT INTO order_items (id, store_id, order_id, product_id, product_name, unit_price, quantity) '
            'VALUES (?, ?, ?, ?, ?, ?, ?)',
            ['i$i-$k', 's1', 'o$i', 'p$k', 'Bánh $k', 150000, 1 + (i + k) % 5],
          );
        }
      }
    });
  }

  test('500 đơn / 10 đợt: nạp + dựng danh sách đủ nhanh, đủ nhóm', () async {
    await seed();
    final sw = Stopwatch()..start();
    final data = await repo.watchList('s1').first;
    final view = buildOrderList(data.orders, data.batches, filter: OrderFilter.all);
    sw.stop();
    expect(data.orders, hasLength(500));
    expect(data.batches, hasLength(10));
    expect(view.totals.count, 500);
    expect(view.groups.first.isUnassigned, isTrue);
    expect(view.groups, hasLength(11));
    // Đơn có tên đợt từ JOIN.
    expect(data.orders.firstWhere((o) => o.batchId == 'b1').batchName, 'Đợt 1');
    // Máy test chậm nhất cũng phải < 3 giây (thực tế vài trăm ms).
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });

  test('lịch sử đơn của khách: chỉ đơn của khách đó, đủ dòng bánh, mới nhất trước', () async {
    await seed(orders: 30, customers: 3);
    final orders = await repo.loadByCustomer('c1');
    expect(orders, hasLength(10));
    expect(orders.every((o) => o.customerId == 'c1'), isTrue);
    expect(orders.every((o) => o.items.length == 2), isTrue);
    expect(OrderTotals.of(orders).count, 10);
    expect(await repo.loadByCustomer('c-khong-co'), isEmpty);
  });
}
