// Test GIỮ LẠI: lượt nấu (bước 4.1) trên database PowerSync thật – số lượt tự tăng, bỏ ô 0,
// sửa thay toàn bộ dòng, xóa kèm dòng, chặn lượt rỗng, tổng đã nấu.
import 'dart:io';

import 'package:bakery_erp/core/calc/cooking_calc.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/batches/data/cooking_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late CookingRepository repo;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_cooking_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    repo = CookingRepository(db: db);
    await db.execute(
      "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('dau', 's1', 'Bánh tét nhân đậu', 1, 1)",
    );
    await db.execute(
      "INSERT INTO products (id, store_id, name, price, is_active) VALUES ('chuoi', 's1', 'Bánh tét nhân chuối', 1, 1)",
    );
  });

  tearDown(() => db.close());

  Future<String> save(Map<String, int> q, {String? id, String? note}) => repo.save(
    roundId: id,
    batchId: 'b1',
    storeId: 's1',
    cookedAtUtc: DateTime.utc(2026, 11, 3, 3, 30),
    note: note,
    quantities: q,
  );

  test('ghi lượt: round_no tự tăng, ô 0 không lưu, tên bánh + tóm tắt, mới nhất trước', () async {
    await save({'dau': 50, 'chuoi': 20}, note: ' nồi 1 ');
    await save({'dau': 30, 'chuoi': 0});
    final rounds = await repo.loadByBatch('b1');
    expect(rounds.map((r) => r.roundNo), [2, 1]);
    expect(rounds.first.items.map((i) => i.productId), ['dau']);
    expect(rounds.last.note, 'nồi 1');
    expect(rounds.last.summary, contains('50 Bánh tét nhân đậu'));
    expect(rounds.last.summary, startsWith('Lượt 1 – '));
    expect(cookedByProduct(rounds.expand((r) => r.cookedItems)), {'dau': 80, 'chuoi': 20});
    expect(await repo.loadByBatch('b-khac'), isEmpty);
  });

  test('sửa lượt: thay toàn bộ dòng; xóa lượt kèm dòng; chặn lượt rỗng', () async {
    final id = await save({'dau': 50, 'chuoi': 20});
    await save({'chuoi': 7}, id: id);
    var rounds = await repo.loadByBatch('b1');
    expect(rounds.single.items.map((i) => (i.productId, i.quantity)), [('chuoi', 7)]);
    expect(rounds.single.roundNo, 1);

    expect(() => save({'dau': 0}), throwsStateError);
    expect(() => save(const {}), throwsStateError);

    await repo.delete(id);
    rounds = await repo.loadByBatch('b1');
    expect(rounds, isEmpty);
    final left = await db.get('SELECT COUNT(*) AS n FROM cooking_round_items');
    expect(left['n'], 0);
  });
}
