// Test GIỮ LẠI: danh sách đơn (bước 3.4) – thứ tự nhóm, sắp trong nhóm, quá hẹn, tìm, tóm tắt.
import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/features/batches/models/batch.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_list.dart';
import 'package:flutter_test/flutter_test.dart';

Order order(
  String id, {
  String? batchId,
  DateTime? due,
  String? time,
  String? created,
  OrderStatus status = OrderStatus.newOrder,
  String code = 'DH-261025-AAA',
  String customer = 'Chị Lan',
  String? phone,
  int qty = 1,
  int price = 100000,
  int paid = 0,
}) => Order(
  id: id,
  code: code,
  status: status,
  deliveryMethod: DeliveryMethod.pickup,
  customerId: 'c-$customer',
  customerName: customer,
  customerPhone: phone,
  dueDate: due,
  dueTime: time,
  createdAt: created,
  batchId: batchId,
  paidAmount: paid,
  items: [OrderItem(id: 'i-$id', productId: 'p1', productName: 'Bánh tét', unitPrice: price, quantity: qty)],
);

Batch batch(String id, BatchStatus status, {DateTime? expected, String? created, String? name}) =>
    Batch(id: id, storeId: 's1', name: name ?? id, status: status, expectedDate: expected, createdAt: created);

void main() {
  group('thứ tự nhóm', () {
    test(
      'Chưa gán đầu tiên → đợt đang chạy theo ngày giao gần nhất (không ngày xếp sau, rồi giờ tạo) → Hoàn thành cuối',
      () {
        final batches = {
          'done': batch('done', BatchStatus.completed, expected: DateTime(2026, 1, 1)),
          'late': batch('late', BatchStatus.cooking, expected: DateTime(2026, 11, 20)),
          'soon': batch('soon', BatchStatus.delivering, expected: DateTime(2026, 11, 2)),
          'noDateOld': batch('noDateOld', BatchStatus.collecting, created: '2026-10-01T00:00:00Z'),
          'noDateNew': batch('noDateNew', BatchStatus.collecting, created: '2026-10-05T00:00:00Z'),
        };
        final orders = [
          for (final b in batches.keys) order('o-$b', batchId: b, status: OrderStatus.awaitingDelivery),
          order('o-none'),
        ];
        final view = buildOrderList(orders, batches, filter: OrderFilter.all);
        expect(view.groups.map((g) => g.batchId), [null, 'soon', 'late', 'noDateOld', 'noDateNew', 'done']);
        expect(view.groups.first.isUnassigned, isTrue);
        expect(view.groups.last.collapsedByDefault, isTrue);
        expect(view.groups[1].collapsedByDefault, isFalse);
      },
    );

    test('nhóm không còn đơn sau khi lọc thì ẩn', () {
      final batches = {'b1': batch('b1', BatchStatus.collecting), 'b2': batch('b2', BatchStatus.collecting)};
      final orders = [order('1', batchId: 'b1'), order('2', batchId: 'b2', status: OrderStatus.cancelled)];
      final view = buildOrderList(orders, batches);
      expect(view.groups.map((g) => g.batchId), ['b1']);
    });
  });

  group('sắp trong nhóm theo ngày giờ hẹn', () {
    test('có giờ trước, không giờ cuối ngày đó, không ngày cuối cùng; ranh giới nửa đêm', () {
      final d1 = DateTime(2026, 10, 24);
      final d2 = DateTime(2026, 10, 25);
      final orders = [
        order('noDate'),
        order('d2-0000', due: d2, time: '00:00'),
        order('d1-noTime', due: d1),
        order('d1-2359', due: d1, time: '23:59'),
        order('d1-0800', due: d1, time: '08:00'),
      ]..sort(compareOrdersByDue);
      expect(orders.map((o) => o.id), ['d1-0800', 'd1-2359', 'd1-noTime', 'd2-0000', 'noDate']);
    });

    test('cùng ngày giờ → theo giờ tạo (đơn vừa tạo trên máy chưa có giờ tạo → cuối)', () {
      final d = DateTime(2026, 10, 24);
      final orders = [
        order('local', due: d, time: '09:00'),
        order('new', due: d, time: '09:00', created: '2026-10-20T10:00:00Z'),
        order('old', due: d, time: '09:00', created: '2026-10-19T10:00:00Z'),
      ]..sort(compareOrdersByDue);
      expect(orders.map((o) => o.id), ['old', 'new', 'local']);
    });
  });

  group('đơn quá hẹn (giờ Việt Nam)', () {
    // 17:30 UTC ngày 24/10 = 00:30 ngày 25/10 giờ Việt Nam.
    final now = DateTime.utc(2026, 10, 24, 17, 30);

    test('có giờ: quá giờ hẹn → đỏ', () {
      expect(
        isOverdue(
          order('a', due: DateTime(2026, 10, 25), time: '00:15'),
          utcNow: now,
        ),
        isTrue,
      );
      expect(
        isOverdue(
          order('b', due: DateTime(2026, 10, 25), time: '00:45'),
          utcNow: now,
        ),
        isFalse,
      );
    });

    test('không giờ: quá hẹn khi đã sang ngày hôm sau', () {
      expect(isOverdue(order('c', due: DateTime(2026, 10, 24)), utcNow: now), isTrue);
      expect(isOverdue(order('d', due: DateTime(2026, 10, 25)), utcNow: now), isFalse);
    });

    test('chỉ đơn chưa giao (Mới / Chờ giao / Treo); không ngày hẹn → không', () {
      final past = DateTime(2026, 10, 1);
      expect(
        isOverdue(
          order('e', due: past, status: OrderStatus.onHold),
          utcNow: now,
        ),
        isTrue,
      );
      expect(
        isOverdue(
          order('f', due: past, status: OrderStatus.delivered),
          utcNow: now,
        ),
        isFalse,
      );
      expect(
        isOverdue(
          order('g', due: past, status: OrderStatus.cancelled),
          utcNow: now,
        ),
        isFalse,
      );
      expect(isOverdue(order('h'), utcNow: now), isFalse);
    });
  });

  group('tìm', () {
    final o = order('1', code: 'DH-261025-7KQ', customer: 'Chị Lần', phone: '0912345678');

    test('mã đơn một phần, không phân biệt hoa thường', () {
      expect(matchesOrderSearch(o, '7kq'), isTrue);
      expect(matchesOrderSearch(o, '261025-7K'), isTrue);
      expect(matchesOrderSearch(o, 'xyz'), isFalse);
    });

    test('tên khách không dấu, SĐT có / không khoảng trắng', () {
      expect(matchesOrderSearch(o, 'chi lan'), isTrue);
      expect(matchesOrderSearch(o, '0912 345'), isTrue);
      expect(matchesOrderSearch(o, '345678'), isTrue);
    });
  });

  test('bộ lọc + dòng tóm tắt + số đơn mỗi chip (theo chữ đang tìm)', () {
    final orders = [
      order('1', qty: 10, customer: 'Lan'),
      order('2', qty: 5, status: OrderStatus.awaitingDelivery, customer: 'Lan'),
      order('3', qty: 7, status: OrderStatus.onHold, customer: 'Lan'),
      order('4', qty: 3, status: OrderStatus.delivered, customer: 'Hoa'),
      order('5', qty: 2, status: OrderStatus.cancelled, customer: 'Hoa'),
    ];
    final active = buildOrderList(orders, const {});
    expect((active.totals.count, active.totals.items, active.totals.amount), (2, 15, 1500000));
    expect(active.filterCounts, {
      OrderFilter.active: 2,
      OrderFilter.onHold: 1,
      OrderFilter.delivered: 1,
      OrderFilter.cancelled: 1,
      OrderFilter.all: 5,
    });

    final hoaAll = buildOrderList(orders, const {}, filter: OrderFilter.all, query: 'hoa');
    // 2 đơn: 1 Đã giao (3 bánh) + 1 Hủy (không tính vào số bánh / tiền).
    expect((hoaAll.totals.count, hoaAll.totals.items, hoaAll.totals.invalidCount), (2, 3, 1));
    expect(hoaAll.filterCounts[OrderFilter.active], 0);

    final onHold = buildOrderList(orders, const {}, filter: OrderFilter.onHold);
    expect(onHold.totals.count, 1);
  });

  test('hiệu năng: 500 đơn / 10 đợt lọc + tìm + nhóm nhanh', () {
    final batches = {
      for (var b = 0; b < 10; b++) 'b$b': batch('b$b', BatchStatus.values[b % 4], expected: DateTime(2026, 11, 1 + b)),
    };
    final orders = [
      for (var i = 0; i < 500; i++)
        order(
          'o$i',
          batchId: i % 11 == 0 ? null : 'b${i % 10}',
          due: DateTime(2026, 11, 1 + i % 20),
          time: i.isEven ? '${(i % 24).toString().padLeft(2, '0')}:00' : null,
          code: 'DH-2611${(i % 28).toString().padLeft(2, '0')}-${i.toRadixString(36).toUpperCase()}',
          customer: 'Khách số $i',
          status: OrderStatus.values[i % 5],
          qty: 1 + i % 9,
        ),
    ];
    final sw = Stopwatch()..start();
    for (var r = 0; r < 10; r++) {
      buildOrderList(orders, batches, filter: OrderFilter.values[r % 5], query: r.isEven ? '' : 'khach so 1');
    }
    sw.stop();
    // 10 lần dựng lại < 1 giây (mỗi lần gõ phím ~ vài chục ms).
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });

  group('thanh toán trong danh sách', () {
    // 4 đơn 1.000.000 đ: chưa trả / cọc 300k / trả đủ / trả dư; + 1 đơn Hủy đã thu 200k.
    final orders = [
      order('unpaid', qty: 10),
      order('deposit', qty: 10, paid: 300000),
      order('paid', qty: 10, paid: 1000000),
      order('over', qty: 10, paid: 1200000),
      order('cancel', qty: 10, paid: 200000, status: OrderStatus.cancelled),
    ];

    test('lọc thanh toán kết hợp lọc trạng thái; "Đã trả đủ" và "Trả dư" tách riêng', () {
      List<String> ids(PaymentFilter p, [OrderFilter f = OrderFilter.active]) => buildOrderList(
        orders,
        const {},
        filter: f,
        payment: p,
      ).groups.expand((g) => g.orders).map((o) => o.id).toList()..sort();
      expect(ids(PaymentFilter.unpaid), ['unpaid']);
      expect(ids(PaymentFilter.deposit), ['deposit']);
      expect(ids(PaymentFilter.paid), ['paid']);
      expect(ids(PaymentFilter.overpaid), ['over']);
      expect(ids(PaymentFilter.all), ['deposit', 'over', 'paid', 'unpaid']);
      expect(ids(PaymentFilter.deposit, OrderFilter.cancelled), ['cancel']);
    });

    test('số trên chip: trạng thái theo lọc thanh toán, thanh toán theo lọc trạng thái', () {
      final view = buildOrderList(orders, const {}, payment: PaymentFilter.deposit);
      expect(view.filterCounts[OrderFilter.active], 1);
      expect(view.filterCounts[OrderFilter.cancelled], 1);
      expect(view.paymentCounts, {
        PaymentFilter.all: 4,
        PaymentFilter.unpaid: 1,
        PaymentFilter.deposit: 1,
        PaymentFilter.paid: 1,
        PaymentFilter.overpaid: 1,
      });
    });

    test('tóm tắt: Đã thu / Còn phải thu (đơn Hủy và tiền trả dư không tính vào còn phải thu)', () {
      final all = buildOrderList(orders, const {}, filter: OrderFilter.all).totals;
      expect(all.paid, 300000 + 1000000 + 1200000 + 200000);
      expect(all.due, 1000000 + 700000);
      final group = buildOrderList(orders, const {}).groups.single.totals;
      expect(group.due, 1700000);
    });
  });
}
