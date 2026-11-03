// Test GIỮ LẠI: gán / bỏ đơn khỏi đợt và cờ "Đơn đặt thêm" trên database PowerSync thật.
import 'dart:io';
import 'dart:math';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/order_status_flow.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/core/theme/batch_palette.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late BatchRepository batches;
  late OrderRepository orders;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_batch_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    batches = BatchRepository(db: db);
    orders = OrderRepository(db: db);
    await db.execute("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
    await db.execute(
      "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('p1', 's1', 'Bánh tét', 150000, 1)",
    );
  });

  tearDown(() => db.close());

  Future<String> newOrder({String? batchId, int qty = 2}) => orders.save(
    OrderDraft(
      customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
      batchId: batchId,
      lines: [LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000, quantity: qty)],
    ),
    storeId: 's1',
    userId: 'u1',
    userName: 'Thảo',
  );

  Future<Order> order(String id) async => (await orders.loadOne(id))!;

  test('gom đơn: đợt Lên đơn → đơn chính; đợt Nấu bánh → Đơn đặt thêm', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt Tết 1');
    final o1 = await newOrder();
    final o2 = await newOrder();
    expect(await batches.assignOrders(b, [o1]), 1);
    expect((await order(o1)).isLateAddition, isFalse);
    expect((await order(o1)).batchName, 'Đợt Tết 1');

    await batches.setStatus(b, BatchStatus.cooking);
    expect(await batches.assignOrders(b, [o2]), 1);
    expect((await order(o2)).isLateAddition, isTrue);
    // Đổi trạng thái đợt không đổi cờ của đơn đã gán.
    expect((await order(o1)).isLateAddition, isFalse);

    final detail = (await batches.loadOne(b))!;
    expect(detail.summary.validOrders, 2);
    expect(detail.summary.lateOrders, 1);
    expect(detail.summary.products.single.main, 2);
    expect(detail.summary.products.single.late, 2);
  });

  test('bỏ khỏi đợt → Chưa gán, hết cờ; chuyển đợt trong form → tính lại theo đợt mới', () async {
    final cooking = await batches.insert(storeId: 's1', name: 'Đợt A');
    await batches.setStatus(cooking, BatchStatus.cooking);
    final collecting = await batches.insert(storeId: 's1', name: 'Đợt B');

    // Tạo đơn gán thẳng vào đợt đang nấu → Đơn đặt thêm.
    final id = await newOrder(batchId: cooking);
    expect((await order(id)).isLateAddition, isTrue);

    // Sửa đơn, chuyển sang đợt đang Lên đơn → hết là Đơn đặt thêm.
    final draft = (await orders.loadDraft(id))!..batchId = collecting;
    await orders.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
    expect((await order(id)).batchId, collecting);
    expect((await order(id)).isLateAddition, isFalse);

    // Sửa đơn mà KHÔNG đổi đợt → giữ cờ cũ dù đợt đã sang Nấu bánh.
    await batches.setStatus(collecting, BatchStatus.cooking);
    final again = (await orders.loadDraft(id))!..note = 'Gọi trước';
    await orders.save(again, storeId: 's1', userId: 'u1', userName: 'Thảo');
    expect((await order(id)).isLateAddition, isFalse);

    await batches.removeOrder(id);
    expect((await order(id)).batchId, isNull);
    expect((await order(id)).isLateAddition, isFalse);
  });

  test('đợt Hoàn thành không nhận đơn; đơn Treo / Hủy không gom được', () async {
    final done = await batches.insert(storeId: 's1', name: 'Đợt cũ');
    await batches.setStatus(done, BatchStatus.completed);
    final o = await newOrder();
    expect(() => batches.assignOrders(done, [o]), throwsStateError);
    expect(() => newOrder(batchId: done), throwsStateError);
    expect(await batches.loadOpen('s1'), isEmpty);

    final open = await batches.insert(storeId: 's1', name: 'Đợt mới');
    await db.execute("UPDATE orders SET status = 'on_hold' WHERE id = ?", [o]);
    expect(await batches.loadUnassignedOrders('s1'), isEmpty);
    expect(await batches.assignOrders(open, [o]), 0);
  });

  test('lùi Nấu bánh → Lên đơn: mọi đơn thành đơn chính; nấu lại chỉ đơn gán sau mới là đặt thêm', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt Tết');
    final o1 = await newOrder(batchId: b);
    await batches.setStatus(b, BatchStatus.cooking);
    final o2 = await newOrder(batchId: b);
    expect((await order(o2)).isLateAddition, isTrue);

    await batches.setStatus(b, BatchStatus.collecting);
    expect((await order(o1)).isLateAddition, isFalse);
    expect((await order(o2)).isLateAddition, isFalse);

    await batches.setStatus(b, BatchStatus.cooking);
    expect((await order(o2)).isLateAddition, isFalse);
    final o3 = await newOrder(batchId: b);
    expect((await order(o3)).isLateAddition, isTrue);
  });

  test('lùi Đang giao → Nấu bánh, Hoàn thành → Đang giao: giữ nguyên nhãn', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt Tết');
    await batches.setStatus(b, BatchStatus.cooking);
    final late = await newOrder(batchId: b);
    await batches.setStatus(b, BatchStatus.delivering);
    await batches.setStatus(b, BatchStatus.completed);
    await batches.setStatus(b, BatchStatus.delivering);
    await batches.setStatus(b, BatchStatus.cooking);
    expect((await order(late)).isLateAddition, isTrue);
  });

  test('khách có đơn chưa giao: lấy đúng đơn + trạng thái đợt để gợi ý', () async {
    final collecting = await batches.insert(storeId: 's1', name: 'Đợt Lên đơn');
    final cooking = await batches.insert(storeId: 's1', name: 'Đợt đang nấu');
    await batches.setStatus(cooking, BatchStatus.cooking);

    final delivered = await newOrder();
    await db.execute("UPDATE orders SET status = 'delivered' WHERE id = ?", [delivered]);
    expect(await orders.loadPendingForCustomer('s1', 'c1'), isEmpty);

    // Chỉ có đơn ở đợt đang nấu → gợi ý tạo đơn mới.
    final inCooking = await newOrder(batchId: cooking);
    var pending = await orders.loadPendingForCustomer('s1', 'c1');
    expect(pending.map((o) => o.id), [inCooking]);
    expect(pending.single.batchStatus, BatchStatus.cooking);
    expect(adviseForExistingOrders(pending.map((o) => o.batchStatus)), ExistingOrderAdvice.createNew);

    // Thêm đơn Treo ở đợt Lên đơn → gợi ý thêm vào đơn cũ.
    final onHold = await newOrder(batchId: collecting);
    await db.execute("UPDATE orders SET status = 'on_hold' WHERE id = ?", [onHold]);
    pending = await orders.loadPendingForCustomer('s1', 'c1');
    expect(pending.map((o) => o.id).toSet(), {inCooking, onHold});
    expect(adviseForExistingOrders(pending.map((o) => o.batchStatus)), ExistingOrderAdvice.addToExisting);

    // Đơn chưa gán đợt → batchStatus null → thêm vào đơn cũ.
    final unassigned = await newOrder();
    pending = await orders.loadPendingForCustomer('s1', 'c1');
    expect(pending.firstWhere((o) => o.id == unassigned).batchStatus, isNull);
    expect(await orders.loadPendingForCustomer('s1', 'c-khac'), isEmpty);
  });

  group('tạo / sửa đơn từ 1 đợt (chọn sẵn đợt)', () {
    // Giống form đơn: draft.batchId = resolvePresetBatch(...) rồi lưu.
    Future<void> applyPresetAndSave(OrderDraft draft, String presetId) async {
      final preset = await batches.loadBatch(presetId);
      draft.batchId = resolvePresetBatch(current: draft.batchId, preset: presetId, presetStatus: preset?.status);
      await orders.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
    }

    OrderDraft blankDraft() => OrderDraft(
      customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
      lines: [LineDraft(productId: 'p1', productName: 'Bánh tét', listPrice: 150000, unitPrice: 150000)],
    );

    test('đơn mới trong đợt Lên đơn → đơn chính; đợt Nấu bánh → Đơn đặt thêm', () async {
      final collecting = await batches.insert(storeId: 's1', name: 'Đợt A');
      final cooking = await batches.insert(storeId: 's1', name: 'Đợt B');
      await batches.setStatus(cooking, BatchStatus.cooking);

      await applyPresetAndSave(blankDraft(), collecting);
      await applyPresetAndSave(blankDraft(), cooking);
      final a = (await batches.loadOne(collecting))!.orders.single;
      final b = (await batches.loadOne(cooking))!.orders.single;
      expect(a.isLateAddition, isFalse);
      expect(b.isLateAddition, isTrue);
    });

    test('Thêm vào đơn cũ CHƯA gán đợt → tự vào đợt đang mở, tính cờ theo đợt', () async {
      final cooking = await batches.insert(storeId: 's1', name: 'Đợt nấu');
      await batches.setStatus(cooking, BatchStatus.cooking);
      final old = await newOrder();
      await applyPresetAndSave((await orders.loadDraft(old))!, cooking);
      expect((await order(old)).batchId, cooking);
      expect((await order(old)).isLateAddition, isTrue);
    });

    test('Thêm vào đơn cũ đã thuộc đợt khác → giữ nguyên đợt và cờ', () async {
      final other = await batches.insert(storeId: 's1', name: 'Đợt cũ');
      final opened = await batches.insert(storeId: 's1', name: 'Đợt đang mở');
      await batches.setStatus(opened, BatchStatus.cooking);
      final old = await newOrder(batchId: other);
      await applyPresetAndSave((await orders.loadDraft(old))!, opened);
      expect((await order(old)).batchId, other);
      expect((await order(old)).isLateAddition, isFalse);
    });
  });

  test('màu đợt: đợt mới tự chọn màu không trùng đợt đang chạy; đợt Hoàn thành nhường màu', () async {
    final a = await batches.insert(storeId: 's1', name: 'A');
    final b = await batches.insert(storeId: 's1', name: 'B');
    final c = await batches.insert(storeId: 's1', name: 'C');
    final colors = [
      for (final id in [a, b, c]) (await batches.loadBatch(id))!.colorIndex,
    ];
    expect(colors.toSet(), hasLength(3));
    expect(colors.every((c) => c != null), isTrue);

    // Đang có 7 đợt chạy → đợt mới chỉ được lấy 1 trong 3 màu còn trống.
    for (final name in ['D', 'E', 'F', 'G']) {
      await batches.insert(storeId: 's1', name: name);
    }
    final open = await batches.loadOpen('s1');
    final usedNow = open.map((x) => x.colorIndex).toSet();
    expect(usedNow, hasLength(7));

    // Đợt A Hoàn thành → màu của A trống lại, đợt mới không trùng 6 đợt còn chạy.
    await batches.setStatus(a, BatchStatus.completed);
    final h = await batches.insert(storeId: 's1', name: 'H');
    final stillOpen = (await batches.loadOpen('s1')).where((x) => x.id != h).map((x) => x.colorIndex);
    expect(stillOpen.contains((await batches.loadBatch(h))!.colorIndex), isFalse);
  });

  test('màu đợt: ngẫu nhiên – cùng hoàn cảnh nhưng hạt giống khác cho màu khác', () async {
    final picked = <int?>{};
    for (var seed = 0; seed < 30; seed++) {
      final repo = BatchRepository(db: db, random: Random(seed));
      final id = await repo.insert(storeId: 's$seed', name: 'Đợt');
      picked.add((await repo.loadBatch(id))!.colorIndex);
    }
    expect(picked.length, greaterThan(3));
  });

  test('màu đợt: đợt cũ chưa có màu hiện màu suy ra; sửa đợt KHÔNG tự ghi màu', () async {
    await db.execute("INSERT INTO batches (id, store_id, name, status) VALUES ('old', 's1', 'Đợt cũ', 'collecting')");
    final old = (await batches.loadBatch('old'))!;
    expect(old.colorIndex, isNull);
    expect(old.effectiveColor, effectiveColorIndex('old', null));

    // Đợt mới tránh màu đang hiển thị của đợt cũ.
    final n = await batches.insert(storeId: 's1', name: 'Mới');
    expect((await batches.loadBatch(n))!.colorIndex, isNot(old.effectiveColor));

    await batches.update('old', name: 'Đợt cũ (sửa)');
    final edited = (await batches.loadBatch('old'))!;
    expect(edited.colorIndex, isNull);
    expect(edited.effectiveColor, old.effectiveColor);

    // Đơn trong đợt mang màu đợt (nhãn tên đợt).
    final o = await newOrder(batchId: 'old');
    expect((await order(o)).batchColor, batchColorAt(old.effectiveColor));
  });

  group('trạng thái đơn đi theo trạng thái đợt (3.6b)', () {
    Future<OrderStatus> st(String id) async => (await order(id)).status;

    test('Bắt đầu giao: đơn Mới → Chờ giao; Treo / Hủy / Đã giao giữ nguyên', () async {
      final b = await batches.insert(storeId: 's1', name: 'Đợt');
      final fresh = await newOrder(batchId: b);
      final held = await newOrder(batchId: b);
      final cancelled = await newOrder(batchId: b);
      final delivered = await newOrder(batchId: b);
      await orders.changeStatus(held, OrderAction.hold);
      await orders.changeStatus(cancelled, OrderAction.cancel);
      await orders.changeStatus(delivered, OrderAction.toAwaiting);
      await orders.changeStatus(delivered, OrderAction.deliver);
      final outside = await newOrder(); // không thuộc đợt

      await batches.setStatus(b, BatchStatus.cooking);
      expect(await st(fresh), OrderStatus.newOrder); // chưa tới giai đoạn giao
      await batches.setStatus(b, BatchStatus.delivering);
      expect(await st(fresh), OrderStatus.awaitingDelivery);
      expect(await st(held), OrderStatus.onHold);
      expect(await st(cancelled), OrderStatus.cancelled);
      expect(await st(delivered), OrderStatus.delivered);
      expect(await st(outside), OrderStatus.newOrder);
    });

    test('lùi Đang giao → Nấu bánh: mặc định Chờ giao về Mới; chọn "không" thì giữ; Đã giao giữ nguyên', () async {
      final b = await batches.insert(storeId: 's1', name: 'Đợt');
      final a = await newOrder(batchId: b);
      final d = await newOrder(batchId: b);
      await batches.setStatus(b, BatchStatus.cooking);
      await batches.setStatus(b, BatchStatus.delivering);
      await orders.changeStatus(d, OrderAction.deliver);

      await batches.setStatus(b, BatchStatus.cooking, demoteAwaiting: false);
      expect(await st(a), OrderStatus.awaitingDelivery);
      await batches.setStatus(b, BatchStatus.delivering);
      await batches.setStatus(b, BatchStatus.cooking);
      expect(await st(a), OrderStatus.newOrder);
      expect(await st(d), OrderStatus.delivered);
    });

    test('tạo mới / gom vào đợt Đang giao → Chờ giao (cờ đặt thêm theo quy tắc cũ)', () async {
      final b = await batches.insert(storeId: 's1', name: 'Đợt');
      await batches.setStatus(b, BatchStatus.cooking);
      await batches.setStatus(b, BatchStatus.delivering);
      final created = await newOrder(batchId: b);
      expect((await st(created), (await order(created)).isLateAddition), (OrderStatus.awaitingDelivery, true));

      final loose = await newOrder();
      await batches.assignOrders(b, [loose]);
      expect((await st(loose), (await order(loose)).isLateAddition), (OrderStatus.awaitingDelivery, true));
    });

    test('bỏ đơn Chờ giao ra khỏi đợt → về Mới; đổi sang đợt đang nấu trong form → về Mới', () async {
      final b = await batches.insert(storeId: 's1', name: 'Đợt giao');
      await batches.setStatus(b, BatchStatus.cooking);
      await batches.setStatus(b, BatchStatus.delivering);
      final cooking = await batches.insert(storeId: 's1', name: 'Đợt nấu');
      await batches.setStatus(cooking, BatchStatus.cooking);

      final x = await newOrder(batchId: b);
      await batches.removeOrder(x);
      expect(((await order(x)).batchId, await st(x)), (null, OrderStatus.newOrder));

      final y = await newOrder(batchId: b);
      final draft = (await orders.loadDraft(y))!..batchId = cooking;
      await orders.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
      expect(((await order(y)).batchId, await st(y)), (cooking, OrderStatus.newOrder));
    });

    test('sửa đơn KHÔNG đổi đợt trong đợt đã Hoàn thành: vẫn lưu được, không đổi trạng thái', () async {
      final b = await batches.insert(storeId: 's1', name: 'Đợt');
      final o = await newOrder(batchId: b);
      await batches.setStatus(b, BatchStatus.completed);
      final draft = (await orders.loadDraft(o))!..note = 'gọi trước';
      await orders.save(draft, storeId: 's1', userId: 'u1', userName: 'Thảo');
      expect(((await order(o)).note, await st(o)), ('gọi trước', OrderStatus.newOrder));
    });
  });

  test('đổi tay: đơn chính ↔ đơn đặt thêm', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt Tết');
    final o = await newOrder(batchId: b);
    await batches.setLateAddition(o, late: true);
    expect((await order(o)).isLateAddition, isTrue);
    await batches.setLateAddition(o, late: false);
    expect((await order(o)).isLateAddition, isFalse);
  });

  test('xóa đợt chỉ khi không còn đơn (kể cả Treo / Hủy)', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt X');
    final o = await newOrder(batchId: b);
    await db.execute("UPDATE orders SET status = 'cancelled' WHERE id = ?", [o]);
    expect(() => batches.delete(b), throwsStateError);
    // Đơn Hủy không tính vào tổng nhưng vẫn nằm trong đợt.
    final detail = (await batches.loadOne(b))!;
    expect(detail.summary.validOrders, 0);
    expect(detail.summary.invalidOrders, 1);

    await batches.removeOrder(o);
    await batches.delete(b);
    expect(await batches.loadOne(b), isNull);
  });

  test('trùng tên đợt: tìm được (để cảnh báo), không phân biệt hoa thường / khoảng trắng', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt  Tết 1 ');
    expect((await batches.findSameName('s1', 'đợt tết 1'))?.id, b);
    expect(await batches.findSameName('s1', 'đợt tết 1', excludeId: b), isNull);
    expect(await batches.findSameName('s1', 'Đợt Tết 2'), isNull);
  });

  test('completed_at (bước 6.1): ghi khi Hoàn thành, giữ khi bấm lại, xóa khi lùi', () async {
    final b = await batches.insert(storeId: 's1', name: 'Đợt Tết');
    final t = DateTime.utc(2026, 1, 31, 17, 30);
    await batches.setStatus(b, BatchStatus.cooking);
    expect((await batches.loadBatch(b))!.completedAt, isNull);
    await batches.setStatus(b, BatchStatus.completed, nowUtc: t);
    expect((await batches.loadBatch(b))!.completedAt, t);
    await batches.setStatus(b, BatchStatus.completed, nowUtc: t.add(const Duration(days: 3)));
    expect((await batches.loadBatch(b))!.completedAt, t); // đã Hoàn thành → giữ thời điểm cũ
    await batches.setStatus(b, BatchStatus.delivering);
    expect((await batches.loadBatch(b))!.completedAt, isNull);
  });
}
