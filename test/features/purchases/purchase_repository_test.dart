// Test GIỮ LẠI: phiếu đi chợ (bước 5.1) trên database PowerSync thật – danh sách Cần mua (bung bán
// thành phẩm, ghim đứng đầu, chỉ đơn hợp lệ), mua / cộng thêm / thay số, hệ số lúc mua, chia tiền phiếu
// nhiều đợt, số món còn thiếu của đợt, chặn đợt Hoàn thành, xóa phiếu.
import 'dart:io';

import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/batches/data/batch_repository.dart';
import 'package:bakery_erp/features/orders/data/order_repository.dart';
import 'package:bakery_erp/features/orders/models/order.dart';
import 'package:bakery_erp/features/orders/models/order_draft.dart';
import 'package:bakery_erp/features/purchases/data/purchase_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late PurchaseRepository repo;
  late BatchRepository batches;
  late String a;
  late String b;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_purchase_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    repo = PurchaseRepository(db: db);
    batches = BatchRepository(db: db);
    final orders = OrderRepository(db: db);
    Future<void> sql(String s) => db.execute(s);
    await sql("INSERT INTO customers (id, store_id, name, is_active) VALUES ('c1', 's1', 'Chị Lan', 1)");
    // Nguyên liệu: nếp (ghim, g / kg), đậu xanh (g / kg), lá chuối (vật tư, lá / xấp 50), nhân đậu (bán thành phẩm).
    await sql(
      "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_pinned, is_active) "
      "VALUES ('nep', 's1', 'Gạo nếp', 'raw', 'g', 'kg', 1000, 1, 1)",
    );
    await sql(
      "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
      "VALUES ('dau', 's1', 'Đậu xanh', 'raw', 'g', 'kg', 1000, 1)",
    );
    await sql(
      "INSERT INTO ingredients (id, store_id, name, kind, base_unit, purchase_unit, purchase_factor, is_active) "
      "VALUES ('la', 's1', 'Lá chuối', 'packaging', 'lá', 'xấp', 50, 1)",
    );
    await sql(
      "INSERT INTO ingredients (id, store_id, name, kind, base_unit, batch_yield, is_active) "
      "VALUES ('nhan', 's1', 'Nhân đậu', 'semi', 'g', 1000, 1)",
    );
    await sql(
      "INSERT INTO semi_components (id, store_id, semi_id, component_id, quantity) VALUES ('s1c', 's1', 'nhan', 'dau', 600)",
    );
    await sql(
      "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('tet', 's1', 'Bánh tét', 100000, 1)",
    );
    // 1 bánh: 500 g nếp, 6 lá, 200 g nhân đậu.
    for (final (id, ing, q) in [('r1', 'nep', 500), ('r2', 'la', 6), ('r3', 'nhan', 200)]) {
      await sql(
        "INSERT INTO product_ingredients (id, store_id, product_id, ingredient_id, quantity) VALUES ('$id', 's1', 'tet', '$ing', $q)",
      );
    }
    a = await batches.insert(storeId: 's1', name: 'Đợt A');
    b = await batches.insert(storeId: 's1', name: 'Đợt B');
    Future<String> order(String batch, int qty) => orders.save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        batchId: batch,
        lines: [
          LineDraft(productId: 'tet', productName: 'Bánh tét', listPrice: 100000, unitPrice: 100000, quantity: qty),
        ],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
    await order(a, 100);
    await order(b, 20);
    final held = await order(a, 50); // đơn Treo – không tính
    await db.execute("UPDATE orders SET status = 'on_hold' WHERE id = ?", [held]);
  });

  tearDown(() => db.close());

  test('danh sách Cần mua: chỉ đơn hợp lệ, bung bán thành phẩm, ghim đứng đầu, gợi ý làm tròn lên', () async {
    final p = await repo.create(storeId: 's1', batchIds: [a]);
    final data = (await repo.loadShopping(p))!;
    expect(data.batches.map((x) => x.name), ['Đợt A']);
    final raw = data.list.raw;
    expect(raw.map((r) => r.ingredient.name), ['Gạo nếp', 'Đậu xanh']); // ghim trước; không có Nhân đậu
    expect(raw.first.neededBase, 50000); // 100 bánh × 500 g
    expect(raw.first.suggested, 50);
    expect(raw[1].neededBase, closeTo(12000, 1e-6)); // 20 mẻ nhân × 600 g đậu
    expect(data.list.packaging.single.suggested, 12); // 600 lá ÷ 50 = 12 xấp
    expect((data.list.boughtCount, data.list.rowCount), (0, 3));
  });

  test('mua 60 kg nếp 1.000.000 đ → Đủ; cộng thêm / thay số; hệ số lúc mua; chặn bán thành phẩm', () async {
    final p = await repo.create(storeId: 's1', batchIds: [a]);
    await repo.saveItem(purchaseId: p, ingredientId: 'nep', quantity: 60, totalPrice: 1000000);
    var nep = (await repo.loadShopping(p))!.list.raw.first;
    expect((nep.boughtHere, nep.isEnough, nep.item!.factor), (true, true, 1000));
    expect(nep.item!.unitPriceValue!.round(), 16667);

    await repo.saveItem(purchaseId: p, ingredientId: 'nep', quantity: 5, totalPrice: 80000, addToExisting: true);
    nep = (await repo.loadShopping(p))!.list.raw.first;
    expect((nep.item!.quantity, nep.item!.totalPrice), (65, 1080000));

    // Đổi hệ số nguyên liệu sau khi mua → dòng cũ giữ hệ số lúc mua; "thay số" lưu hệ số mới.
    await db.execute("UPDATE ingredients SET purchase_factor = 500 WHERE id = 'nep'");
    expect((await repo.loadShopping(p))!.list.raw.first.item!.factor, 1000);
    await repo.saveItem(purchaseId: p, ingredientId: 'nep', quantity: 100, totalPrice: 900000);
    nep = (await repo.loadShopping(p))!.list.raw.first;
    expect((nep.item!.quantity, nep.item!.factor, nep.item!.totalPrice), (100, 500, 900000));
    final rows = await db.getAll('SELECT id FROM purchase_items');
    expect(rows, hasLength(1)); // vẫn 1 dòng / nguyên liệu / phiếu

    expect(() => repo.saveItem(purchaseId: p, ingredientId: 'nhan', quantity: 1, totalPrice: 1), throwsStateError);
    expect(() => repo.saveItem(purchaseId: p, ingredientId: 'dau', quantity: 0, totalPrice: 1), throwsStateError);

    await repo.deleteItem(rows.single['id'] as String);
    expect((await repo.loadShopping(p))!.list.boughtCount, 0);
  });

  test('phiếu gắn 2 đợt: tiền chia theo lượng cần; còn thiếu của đợt; đi chợ bổ sung', () async {
    final p = await repo.create(storeId: 's1', batchIds: [a, b]);
    // A cần 600 lá, B cần 120 lá → 10 xấp 100.000 đ chia 5 : 1.
    await repo.saveItem(purchaseId: p, ingredientId: 'la', quantity: 10, totalPrice: 120000);
    final shopA = await repo.loadBatchShopping(a, 's1');
    final shopB = await repo.loadBatchShopping(b, 's1');
    expect(shopA.shares.single.amount, 100000);
    expect(shopB.shares.single.amount, 20000);
    // 10 xấp = 500 lá chia 5 : 1 → A ~416,7 lá (cần 600), B ~83,3 lá (cần 120) → cả 2 đợt còn thiếu lá.
    expect(shopA.missingCount, 3); // nếp, đậu xanh, lá
    expect(shopB.missingCount, 3);
  });

  test('đi chợ bổ sung: phiếu mới chỉ gắn 1 đợt cộng vào "đã mua" của đợt đó', () async {
    final p1 = await repo.create(storeId: 's1', batchIds: [b]);
    await repo.saveItem(purchaseId: p1, ingredientId: 'nep', quantity: 10, totalPrice: 200000); // B cần 10 kg
    var shopB = await repo.loadBatchShopping(b, 's1');
    expect(shopB.missingCount, 2); // còn đậu xanh + lá
    // Có đơn đặt thêm sau khi đi chợ → thiếu nếp lại.
    await OrderRepository(db: db).save(
      OrderDraft(
        customer: const DraftCustomer(id: 'c1', name: 'Chị Lan'),
        batchId: b,
        lines: [
          LineDraft(productId: 'tet', productName: 'Bánh tét', listPrice: 100000, unitPrice: 100000, quantity: 4),
        ],
      ),
      storeId: 's1',
      userId: 'u1',
      userName: 'Thảo',
    );
    shopB = await repo.loadBatchShopping(b, 's1');
    expect(shopB.missingCount, 3);
    final p2 = await repo.create(storeId: 's1', batchIds: [b]);
    final nep = (await repo.loadShopping(p2))!.list.raw.first;
    expect(nep.suggested, 2); // cần 12 kg, đã mua 10 kg → còn 2 kg
    expect(shopB.shares.single.amount, 200000);
  });

  test('không gắn đợt Hoàn thành; đổi đợt; xóa phiếu kèm dòng + liên kết', () async {
    await batches.setStatus(b, BatchStatus.completed);
    expect(() => repo.create(storeId: 's1', batchIds: [b]), throwsStateError);
    final p = await repo.create(storeId: 's1', batchIds: [a]);
    expect(() => repo.setBatches(p, [a, b]), throwsStateError);
    expect(() => repo.setBatches(p, const []), throwsStateError);
    final c = await batches.insert(storeId: 's1', name: 'Đợt C');
    await repo.setBatches(p, [c]);
    expect((await repo.loadShopping(p))!.purchase.batchIds, [c]);

    await repo.saveItem(purchaseId: p, ingredientId: 'nep', quantity: 1, totalPrice: 20000);
    await repo.delete(p);
    expect(await repo.loadShopping(p), isNull);
    for (final t in ['purchase_items', 'purchase_batches', 'purchases']) {
      expect((await db.get('SELECT COUNT(*) AS n FROM $t'))['n'], 0, reason: t);
    }
    expect((await OrderRepository(db: db).loadAll('s1')).where((o) => o.status == OrderStatus.onHold), hasLength(1));
  });
}
