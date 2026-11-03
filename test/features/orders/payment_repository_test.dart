// Test GIỮ LẠI: thanh toán (bước 3.5) trên database PowerSync thật – chặn vượt số còn lại,
// chặn đơn Đã hủy, sửa trong giới hạn, xóa, người thu, trạng thái thanh toán của đơn.
import 'dart:io';

import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/data/payment_repository.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/orders/models/payment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late OrderRepository orders;
  late PaymentRepository payments;
  late String orderId;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_payment_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    orders = OrderRepository(db: db);
    payments = PaymentRepository(db: db);
    await db.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
    // Đơn 1.000.000 đ: 2 bánh × (450.000 + topping 25.000 × 2 phần).
    orderId = await orders.save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        lines: [
          LineDraft(
            productId: 'p1',
            productName: 'Bánh tét',
            listPrice: 450000,
            unitPrice: 450000,
            quantity: 2,
            toppings: [ToppingDraft(toppingId: 't1', name: 'Trứng muối', unitPrice: 25000, portions: 2)],
          ),
        ],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
  });

  tearDown(() => db.close());

  Future<String> pay(int amount, {String? id, PaymentMethod method = PaymentMethod.cash, String user = 'Thảo'}) =>
      payments.save(
        paymentId: id,
        orderId: orderId,
        amount: amount,
        method: method,
        paidAtUtc: DateTime.utc(2026, 11, 3, 3, 30),
        note: ' cọc ',
        userId: 'u-$user',
        userName: user,
      );

  test('nhiều lần trả → trạng thái + người thu + ngày giờ', () async {
    expect((await orders.loadOne(orderId))!.paymentStatus, PaymentStatus.unpaid);

    await pay(300000);
    var o = (await orders.loadOne(orderId))!;
    expect(o.total, 1000000);
    expect((o.paidAmount, o.remaining, o.paymentStatus), (300000, 700000, PaymentStatus.deposit));

    await pay(700000, method: PaymentMethod.transfer, user: 'Hoa');
    o = (await orders.loadOne(orderId))!;
    expect((o.paidAmount, o.amountDue, o.paymentStatus), (1000000, 0, PaymentStatus.paid));

    final list = await payments.loadByOrder(orderId);
    expect(list, hasLength(2));
    expect(list.map((p) => p.createdByName).toSet(), {'Thảo', 'Hoa'});
    expect(list.first.note, 'cọc');
    expect(list.first.paidAt, DateTime.utc(2026, 11, 3, 3, 30));
    final row = await db.get('SELECT created_by FROM payments WHERE id = ?', [list.first.id]);
    expect(row['created_by'], startsWith('u-'));
  });

  test('chặn số tiền ≤ 0 hoặc vượt số còn lại', () async {
    await pay(600000);
    expect(() => pay(400001), throwsA(isA<StateError>().having((e) => e.message, 'message', contains('400.000 đ'))));
    expect(() => pay(0), throwsStateError);
    expect(() => pay(-1000), throwsStateError);
    await pay(400000); // đúng bằng số còn lại → được
    expect(() => pay(1000), throwsStateError); // đã trả đủ
  });

  test('sửa lần trả: giới hạn = số còn lại + chính số tiền đang sửa; xóa lần trả', () async {
    final first = await pay(300000);
    await pay(500000);
    // Còn lại 200.000 → sửa lần đầu tối đa 500.000.
    await pay(500000, id: first);
    expect((await orders.loadOne(orderId))!.paidAmount, 1000000);
    expect(() => pay(500001, id: first), throwsStateError);

    await payments.delete(first);
    final o = (await orders.loadOne(orderId))!;
    expect((o.paidAmount, o.paymentStatus), (500000, PaymentStatus.deposit));
  });

  test('đơn Đã hủy: không ghi thêm tiền; sửa / xóa lần trả cũ vẫn được', () async {
    final p = await pay(300000);
    await db.execute("UPDATE orders SET status = 'cancelled' WHERE id = ?", [orderId]);
    expect(() => pay(100000), throwsA(isA<StateError>().having((e) => e.message, 'message', contains('Hủy'))));
    final o = (await orders.loadOne(orderId))!;
    expect(o.amountDue, 0); // đơn hủy không còn phải thu
    expect(o.paidAmount, 300000);
    await pay(100000, id: p); // hoàn một phần ngoài app rồi sửa lại
    expect((await orders.loadOne(orderId))!.paidAmount, 100000);
    await payments.delete(p);
    expect((await orders.loadOne(orderId))!.paidAmount, 0);
  });

  test('sửa đơn làm tổng thấp hơn số đã trả → Trả dư (vẫn lưu được)', () async {
    await pay(1000000);
    final draft = (await orders.loadDraft(orderId))!..lines.first.quantity = 1;
    await orders.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
    final o = (await orders.loadOne(orderId))!;
    expect(o.total, 500000);
    expect((o.paymentStatus, o.remaining, o.amountDue), (PaymentStatus.overpaid, -500000, 0));
  });
}
