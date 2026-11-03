// Test GIỮ LẠI: bộ tính đợt bánh (lib/core/calc/batch_calc.dart).
import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:flutter_test/flutter_test.dart';

BatchLineInput tet(int qty, {int eggs = 0}) => BatchLineInput(
  productId: 'p1',
  name: 'Bánh tét',
  quantity: qty,
  unitPrice: 150000,
  toppings: [
    if (eggs > 0) BatchToppingInput(toppingId: 't1', name: 'Trứng muối', unitPrice: 10000, portionsPerItem: eggs),
  ],
);

BatchLineInput u(int qty) => BatchLineInput(productId: 'p2', name: 'Bánh ú', quantity: qty, unitPrice: 30000);

void main() {
  group('cờ Đơn đặt thêm theo trạng thái đợt', () {
    test('Lên đơn → không; Nấu bánh / Đang giao → có', () {
      expect(lateAdditionFor(BatchStatus.collecting), isFalse);
      expect(lateAdditionFor(BatchStatus.cooking), isTrue);
      expect(lateAdditionFor(BatchStatus.delivering), isTrue);
    });

    test('Hoàn thành → không cho gán', () {
      expect(() => lateAdditionFor(BatchStatus.completed), throwsStateError);
      expect(BatchStatus.completed.acceptsOrders, isFalse);
      expect(BatchStatus.cooking.acceptsOrders, isTrue);
    });

    test('bước tới / lùi', () {
      expect(BatchStatus.collecting.next, BatchStatus.cooking);
      expect(BatchStatus.completed.next, isNull);
      expect(BatchStatus.collecting.previous, isNull);
      expect(BatchStatus.delivering.previous, BatchStatus.cooking);
    });
  });

  test('chỉ lùi Nấu bánh → Lên đơn mới biến đơn đặt thêm thành đơn chính', () {
    expect(clearsLateFlags(BatchStatus.cooking, BatchStatus.collecting), isTrue);
    expect(clearsLateFlags(BatchStatus.delivering, BatchStatus.cooking), isFalse);
    expect(clearsLateFlags(BatchStatus.completed, BatchStatus.delivering), isFalse);
    expect(clearsLateFlags(BatchStatus.collecting, BatchStatus.cooking), isFalse);
    expect(clearsLateFlags(BatchStatus.cooking, BatchStatus.delivering), isFalse);
  });

  test('đơn hợp lệ / gom được', () {
    expect(isValidOrderStatus('new'), isTrue);
    expect(isValidOrderStatus('delivered'), isTrue);
    expect(isValidOrderStatus('on_hold'), isFalse);
    expect(isValidOrderStatus('cancelled'), isFalse);
    expect(isAssignableOrderStatus('new'), isTrue);
    expect(isAssignableOrderStatus('awaiting_delivery'), isTrue);
    expect(isAssignableOrderStatus('delivered'), isFalse);
    expect(isAssignableOrderStatus('on_hold'), isFalse);
  });

  group('summarizeBatch', () {
    test('tách Đơn chính / Đặt thêm theo loại bánh, topping và tiền', () {
      final s = summarizeBatch([
        BatchOrderInput(statusCode: 'new', isLateAddition: false, lines: [tet(10, eggs: 2), u(5)]),
        BatchOrderInput(statusCode: 'awaiting_delivery', isLateAddition: false, lines: [tet(4)]),
        BatchOrderInput(statusCode: 'new', isLateAddition: true, lines: [tet(3, eggs: 1)]),
      ]);
      expect(s.validOrders, 3);
      expect(s.lateOrders, 1);
      expect(s.invalidOrders, 0);

      final tetCount = s.products.firstWhere((p) => p.id == 'p1');
      expect((tetCount.main, tetCount.late, tetCount.total), (14, 3, 17));
      final uCount = s.products.firstWhere((p) => p.id == 'p2');
      expect((uCount.main, uCount.late, uCount.total), (5, 0, 5));
      expect(s.totalItems, 22);
      // Sắp xếp theo tổng giảm dần.
      expect(s.products.first.id, 'p1');

      // Topping: số phần mỗi bánh × số bánh.
      final egg = s.toppings.single;
      expect((egg.main, egg.late), (20, 3));

      expect(s.mainRevenue, 10 * (150000 + 20000) + 5 * 30000 + 4 * 150000);
      expect(s.lateRevenue, 3 * (150000 + 10000));
      expect(s.revenue, s.mainRevenue + s.lateRevenue);
    });

    test('chỉ tính đơn hợp lệ: bỏ qua đơn Treo / Hủy', () {
      final s = summarizeBatch([
        BatchOrderInput(statusCode: 'new', isLateAddition: false, lines: [tet(2)]),
        BatchOrderInput(statusCode: 'delivered', isLateAddition: true, lines: [tet(1)]),
        BatchOrderInput(statusCode: 'on_hold', isLateAddition: false, lines: [tet(100)]),
        BatchOrderInput(statusCode: 'cancelled', isLateAddition: true, lines: [u(50)]),
      ]);
      expect(s.validOrders, 2);
      expect(s.lateOrders, 1);
      expect(s.invalidOrders, 2);
      expect(s.products.single.total, 3);
      expect(s.revenue, 3 * 150000);
    });

    test('đợt trống', () {
      final s = summarizeBatch(const []);
      expect(s.validOrders, 0);
      expect(s.products, isEmpty);
      expect(s.revenue, 0);
    });
  });

  group('gợi ý khi khách đã có đơn chưa giao', () {
    test('đơn chưa giao = Mới / Chờ giao / Treo', () {
      expect(isPendingOrderStatus('new'), isTrue);
      expect(isPendingOrderStatus('awaiting_delivery'), isTrue);
      expect(isPendingOrderStatus('on_hold'), isTrue);
      expect(isPendingOrderStatus('delivered'), isFalse);
      expect(isPendingOrderStatus('cancelled'), isFalse);
    });

    test('đơn cũ chưa gán đợt → gợi ý thêm vào đơn cũ', () {
      expect(adviseForExistingOrders([null]), ExistingOrderAdvice.addToExisting);
    });

    test('đơn cũ thuộc đợt Lên đơn → gợi ý thêm vào đơn cũ', () {
      expect(adviseForExistingOrders([BatchStatus.collecting]), ExistingOrderAdvice.addToExisting);
    });

    test('đơn cũ thuộc đợt Nấu bánh / Đang giao → gợi ý tạo đơn mới', () {
      expect(adviseForExistingOrders([BatchStatus.cooking]), ExistingOrderAdvice.createNew);
      expect(adviseForExistingOrders([BatchStatus.delivering]), ExistingOrderAdvice.createNew);
      expect(adviseForExistingOrders([BatchStatus.cooking, BatchStatus.delivering]), ExistingOrderAdvice.createNew);
    });

    test('nhiều đơn cũ: chỉ cần 1 đơn thêm được → gợi ý thêm vào đơn cũ', () {
      expect(adviseForExistingOrders([BatchStatus.cooking, null]), ExistingOrderAdvice.addToExisting);
      expect(adviseForExistingOrders([BatchStatus.cooking, BatchStatus.collecting]), ExistingOrderAdvice.addToExisting);
      expect(canAddToExistingOrder(BatchStatus.cooking), isFalse);
    });
  });

  test('nhóm theo khách: đơn cùng khách đứng cạnh nhau, giữ thứ tự gặp đầu tiên', () {
    final orders = [('c1', 'A'), ('c2', 'B'), ('c1', 'C'), ('c3', 'D'), ('c2', 'E')];
    final groups = groupKeepingOrder(orders, (o) => o.$1);
    expect(groups.map((g) => g.map((o) => o.$2).join()).toList(), ['AC', 'BE', 'D']);
    expect(groupKeepingOrder(const <(String, String)>[], (o) => o.$1), isEmpty);
  });

  group('chọn sẵn đợt khi mở form đơn từ 1 đợt', () {
    test('đơn chưa gán → lấy đợt chọn sẵn (đợt chưa Hoàn thành)', () {
      expect(resolvePresetBatch(preset: 'b1', presetStatus: BatchStatus.collecting), 'b1');
      expect(resolvePresetBatch(preset: 'b1', presetStatus: BatchStatus.cooking), 'b1');
      expect(resolvePresetBatch(preset: 'b1', presetStatus: BatchStatus.delivering), 'b1');
    });

    test('đơn đã thuộc đợt khác → giữ nguyên, không tự đổi', () {
      expect(resolvePresetBatch(current: 'b0', preset: 'b1', presetStatus: BatchStatus.collecting), 'b0');
    });

    test('đợt Hoàn thành / không còn / không có tham số → không chọn sẵn', () {
      expect(resolvePresetBatch(preset: 'b1', presetStatus: BatchStatus.completed), isNull);
      expect(resolvePresetBatch(preset: 'b1'), isNull);
      expect(resolvePresetBatch(), isNull);
    });
  });

  group('trạng thái đơn đi theo trạng thái đợt (3.6b)', () {
    test('Nấu bánh → Bắt đầu giao: đổi đơn Mới; lùi Đang giao → Nấu bánh: hỏi đổi Chờ giao về Mới', () {
      expect(promotesNewOrders(BatchStatus.cooking, BatchStatus.delivering), isTrue);
      expect(promotesNewOrders(BatchStatus.collecting, BatchStatus.cooking), isFalse);
      expect(promotesNewOrders(BatchStatus.delivering, BatchStatus.completed), isFalse);
      expect(promotesNewOrders(BatchStatus.completed, BatchStatus.delivering), isFalse); // lùi Hoàn thành
      expect(offersDemoteAwaiting(BatchStatus.delivering, BatchStatus.cooking), isTrue);
      expect(offersDemoteAwaiting(BatchStatus.completed, BatchStatus.delivering), isFalse);
      expect(offersDemoteAwaiting(BatchStatus.cooking, BatchStatus.collecting), isFalse);
    });

    test('gán vào đợt Đang giao: Mới → Chờ giao; đợt khác / trạng thái khác giữ nguyên', () {
      expect(statusWhenAssigned('new', BatchStatus.delivering), 'awaiting_delivery');
      expect(statusWhenAssigned('new', BatchStatus.cooking), 'new');
      expect(statusWhenAssigned('new', BatchStatus.collecting), 'new');
      for (final s in ['awaiting_delivery', 'on_hold', 'cancelled', 'delivered']) {
        expect(statusWhenAssigned(s, BatchStatus.delivering), s, reason: s);
      }
    });

    test('bỏ khỏi đợt: Chờ giao → Mới; Treo / Hủy / Đã giao / Mới giữ nguyên', () {
      expect(statusWhenRemoved('awaiting_delivery'), 'new');
      for (final s in ['new', 'on_hold', 'cancelled', 'delivered']) {
        expect(statusWhenRemoved(s), s, reason: s);
      }
    });

    test('đổi đợt trong form = rời đợt cũ rồi gán đợt mới', () {
      // Chờ giao ở đợt đang giao → chuyển sang đợt đang nấu → về Mới.
      expect(statusWhenBatchChanged('awaiting_delivery', hadBatch: true, newBatchStatus: BatchStatus.cooking), 'new');
      // Chờ giao ở đợt A đang giao → đợt B cũng đang giao → vẫn Chờ giao.
      expect(
        statusWhenBatchChanged('awaiting_delivery', hadBatch: true, newBatchStatus: BatchStatus.delivering),
        'awaiting_delivery',
      );
      // Chưa gán, Mới → gán đợt đang giao → Chờ giao.
      expect(
        statusWhenBatchChanged('new', hadBatch: false, newBatchStatus: BatchStatus.delivering),
        'awaiting_delivery',
      );
      // Chưa gán, Chờ giao (đặt tay) → gán đợt Lên đơn → giữ Chờ giao.
      expect(
        statusWhenBatchChanged('awaiting_delivery', hadBatch: false, newBatchStatus: BatchStatus.collecting),
        'awaiting_delivery',
      );
      // Bỏ khỏi đợt.
      expect(statusWhenBatchChanged('awaiting_delivery', hadBatch: true), 'new');
    });

    test('cảnh báo Hoàn thành: đơn hợp lệ chưa giao, liệt kê tối đa 5 mã', () {
      expect(isUndeliveredValid('new'), isTrue);
      expect(isUndeliveredValid('awaiting_delivery'), isTrue);
      expect(isUndeliveredValid('delivered'), isFalse);
      expect(isUndeliveredValid('on_hold'), isFalse);
      expect(isUndeliveredValid('cancelled'), isFalse);
      expect(listCodesShort(['A', 'B']), 'A, B');
      expect(listCodesShort(['1', '2', '3', '4', '5']), '1, 2, 3, 4, 5');
      expect(listCodesShort(['1', '2', '3', '4', '5', '6', '7', '8']), '1, 2, 3, 4, 5 và 3 đơn khác');
    });
  });

  group('lọc nhanh đơn trong chi tiết đợt (3.6c)', () {
    test('mỗi chip đúng trạng thái; Tất cả gồm mọi đơn; số đơn từng chip', () {
      const statuses = ['new', 'new', 'awaiting_delivery', 'delivered', 'on_hold', 'cancelled', 'cancelled'];
      expect(countBatchOrderFilters(statuses), {
        BatchOrderFilter.all: 7,
        BatchOrderFilter.newOrder: 2,
        BatchOrderFilter.awaiting: 1,
        BatchOrderFilter.delivered: 1,
        BatchOrderFilter.onHold: 1,
        BatchOrderFilter.cancelled: 2,
      });
      expect(BatchOrderFilter.awaiting.matches('awaiting_delivery'), isTrue);
      expect(BatchOrderFilter.awaiting.matches('new'), isFalse);
      expect(BatchOrderFilter.all.matches('cancelled'), isTrue);
    });

    test('đợt trống: mọi chip 0; lưu / đọc lựa chọn', () {
      expect(countBatchOrderFilters(const []).values.every((n) => n == 0), isTrue);
      for (final f in BatchOrderFilter.values) {
        expect(BatchOrderFilter.fromCode(f.code), f);
      }
      expect(BatchOrderFilter.fromCode(null), BatchOrderFilter.all);
      expect(BatchOrderFilter.fromCode('la'), BatchOrderFilter.all);
    });
  });
}
