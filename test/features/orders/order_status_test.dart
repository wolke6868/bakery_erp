// Test GIỮ LẠI: đổi trạng thái đơn + xóa đơn (bước 3.6) trên database PowerSync thật.
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/order_status_flow.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/data/payment_repository.dart';
import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/orders/models/payment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late OrderRepository orders;
  late String id;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_status_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    orders = OrderRepository(db: db);
    await db.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
    id = await orders.save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        lines: [
          LineDraft(
            productId: 'p1',
            productName: 'Bánh tét',
            listPrice: 150000,
            unitPrice: 150000,
            quantity: 2,
            toppings: [ToppingDraft(toppingId: 't1', name: 'Trứng', unitPrice: 10000)],
          ),
        ],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
  });

  tearDown(() => db.close());

  Future<Order> load() async => (await orders.loadOne(id))!;

  test('Mới → Chờ giao → Đã giao (ghi giờ giao) → Hoàn tác (xóa giờ giao)', () async {
    await orders.changeStatus(id, OrderAction.toAwaiting);
    expect((await load()).status, OrderStatus.awaitingDelivery);

    final at = DateTime.utc(2026, 11, 3, 3, 30);
    await orders.changeStatus(id, OrderAction.deliver, deliveredAtUtc: at);
    var o = await load();
    expect((o.status, o.deliveredAt), (OrderStatus.delivered, at));

    await orders.changeStatus(id, OrderAction.undoDelivery);
    o = await load();
    expect((o.status, o.deliveredAt), (OrderStatus.awaitingDelivery, null));
  });

  test('Treo / Hủy lưu lý do; Mở lại / Khôi phục xóa lý do', () async {
    await orders.changeStatus(id, OrderAction.hold, note: ' khách hẹn tuần sau ');
    var o = await load();
    expect((o.status, o.statusNote), (OrderStatus.onHold, 'khách hẹn tuần sau'));

    await orders.changeStatus(id, OrderAction.cancel, note: 'khách đổi ý');
    o = await load();
    expect((o.status, o.statusNote), (OrderStatus.cancelled, 'khách đổi ý'));

    await orders.changeStatus(id, OrderAction.restore);
    o = await load();
    expect((o.status, o.statusNote), (OrderStatus.newOrder, null));
  });

  test('chặn chuyển không hợp lệ (ví dụ đã đổi ở máy khác)', () async {
    expect(() => orders.changeStatus(id, OrderAction.deliver), throwsStateError); // Mới không giao thẳng
    await orders.changeStatus(id, OrderAction.cancel);
    expect(() => orders.changeStatus(id, OrderAction.hold), throwsStateError);
  });

  test('Treo / Hủy không tính vào tổng đợt, vẫn giữ gán đợt; khôi phục không đổi cờ đặt thêm', () async {
    final batches = BatchRepository(db: db);
    final b = await batches.insert(storeId: 's1', name: 'Đợt');
    await batches.setStatus(b, BatchStatus.cooking);
    await batches.assignOrders(b, [id]);
    expect((await load()).isLateAddition, isTrue);

    await orders.changeStatus(id, OrderAction.hold);
    var detail = (await batches.loadOne(b))!;
    expect((detail.orders.length, detail.summary.validOrders, detail.summary.revenue), (1, 0, 0));
    expect((await load()).amountDue, 0);

    await orders.changeStatus(id, OrderAction.reopen);
    detail = (await batches.loadOne(b))!;
    expect(detail.summary.validOrders, 1);
    final o = await load();
    expect((o.batchId, o.isLateAddition), (b, true));
  });

  test('xóa đơn kèm dòng bánh + topping khi chưa có thanh toán', () async {
    await orders.delete(id);
    expect(await orders.loadOne(id), isNull);
    final items = await db.get('SELECT COUNT(*) AS n FROM order_items');
    final toppings = await db.get('SELECT COUNT(*) AS n FROM order_item_toppings');
    expect((items['n'], toppings['n']), (0, 0));
  });

  test('đơn đã có thanh toán → không xóa được (hãy Hủy)', () async {
    await PaymentRepository(db: db).save(
      orderId: id,
      amount: 100000,
      method: PaymentMethod.cash,
      paidAtUtc: DateTime.utc(2026, 11, 3),
      userId: 'u1',
      userName: 'Thảo',
    );
    expect(
      () => orders.delete(id),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('hãy Hủy'))),
    );
    expect(await orders.loadOne(id), isNotNull);
  });

  test('giao nhiều đơn cùng lúc (1 transaction) – chỉ đơn Chờ giao; hoàn tác nhiều đơn', () async {
    Future<String> another() => orders.save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        lines: [LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000)],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
    final b = await another();
    final c = await another(); // vẫn Mới → không giao được
    await orders.changeStatus(id, OrderAction.toAwaiting);
    await orders.changeStatus(b, OrderAction.toAwaiting);

    final at = DateTime.utc(2026, 11, 3, 4);
    expect(await orders.deliverMany([id, b, c], deliveredAtUtc: at), 2);
    for (final x in [id, b]) {
      final o = (await orders.loadOne(x))!;
      expect((o.status, o.deliveredAt), (OrderStatus.delivered, at));
    }
    expect((await orders.loadOne(c))!.status, OrderStatus.newOrder);

    expect(await orders.undoDeliveryMany([id, b, c]), 2);
    for (final x in [id, b]) {
      final o = (await orders.loadOne(x))!;
      expect((o.status, o.deliveredAt), (OrderStatus.awaitingDelivery, null));
    }
  });

  test('thu đủ tất cả: 1 lần trả cho MỖI đơn còn nợ, đúng số còn lại; bỏ qua đơn Hủy / đã đủ', () async {
    final payments = PaymentRepository(db: db);
    Future<String> another(int qty) => orders.save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        lines: [
          LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 100000, unitPrice: 100000, quantity: qty),
        ],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
    final deposit = await another(3); // 300.000, cọc 100.000 → còn 200.000
    final full = await another(1); // đã trả đủ
    final cancelled = await another(2);
    Future<void> pay(String o, int amount) => payments.save(
      orderId: o,
      amount: amount,
      method: PaymentMethod.cash,
      paidAtUtc: DateTime.utc(2026, 11, 3),
      userId: 'u1',
      userName: 'Thảo',
    );
    await pay(deposit, 100000);
    await pay(full, 100000);
    await orders.changeStatus(cancelled, OrderAction.cancel);

    final created = await payments.payAllRemaining(
      [id, deposit, full, cancelled],
      method: PaymentMethod.transfer,
      paidAtUtc: DateTime.utc(2026, 11, 3, 5),
      userId: 'u2',
      userName: 'Hoa',
    );
    expect(created, 2); // đơn gốc (còn 320.000) + đơn cọc (còn 200.000)
    for (final x in [id, deposit, full]) {
      expect((await orders.loadOne(x))!.paymentStatus, PaymentStatus.paid, reason: x);
    }
    expect((await orders.loadOne(cancelled))!.paidAmount, 0);
    final last = (await payments.loadByOrder(deposit)).first;
    expect((last.amount, last.method, last.createdByName), (200000, PaymentMethod.transfer, 'Hoa'));
  });
}
