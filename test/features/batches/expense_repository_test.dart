// Test GIỮ LẠI: chi phí khác của đợt (bước 5.2) trên database PowerSync thật – thêm / sửa / xóa,
// chặn tên rỗng / tiền ≤ 0, tên chọn nhanh, chia nhiều đợt trong 1 transaction.
import 'dart:io';

import 'package:bakery_erp/core/calc/expense_calc.dart';
import 'package:bakery_erp/core/data/app_schema.dart';
import 'package:bakery_erp/features/batches/data/expense_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

void main() {
  late PowerSyncDatabase db;
  late ExpenseRepository repo;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('bakery_expense_test');
    db = PowerSyncDatabase(schema: appSchema, path: '${dir.path}/test.db');
    await db.initialize();
    repo = ExpenseRepository(db: db);
  });

  tearDown(() => db.close());

  test('thêm / sửa / xóa; chặn tên rỗng hoặc tiền ≤ 0', () async {
    final id = await repo.insert(storeId: 's1', batchId: 'A', name: '  Gas  ', amount: 350000);
    var list = await repo.loadByBatch('A');
    expect(list.map((e) => (e.name, e.amount)), [('Gas', 350000)]);

    await repo.update(id, name: 'Gas bình 12kg', amount: 400000);
    list = await repo.loadByBatch('A');
    expect(list.single.name, 'Gas bình 12kg');

    expect(() => repo.insert(storeId: 's1', batchId: 'A', name: ' ', amount: 1), throwsStateError);
    expect(() => repo.insert(storeId: 's1', batchId: 'A', name: 'Củi', amount: 0), throwsStateError);
    expect(() => repo.update(id, name: 'Gas', amount: -5), throwsStateError);

    await repo.delete(id);
    expect(await repo.loadByBatch('A'), isEmpty);
  });

  test('chia nhiều đợt: 1 dòng mỗi đợt, tên "(chia N đợt)", tổng khớp', () async {
    final shares = splitExpenseByItems(500000, ['A', 'B', 'C'], (b) => {'A': 100, 'B': 50, 'C': 0}[b]!);
    await repo.insertSplit(storeId: 's1', name: 'Gas', shares: shares);
    final a = await repo.loadByBatch('A');
    final b = await repo.loadByBatch('B');
    expect(a.single.name, 'Gas (chia 3 đợt)');
    expect(a.single.amount + b.single.amount, 500000);
    expect(await repo.loadByBatch('C'), isEmpty); // đợt 0 bánh được 0 đ → không tạo dòng
  });

  test('tên chọn nhanh: mặc định + tên đã dùng của cửa hàng (bỏ hậu tố chia, bỏ trùng)', () async {
    await repo.insert(storeId: 's1', batchId: 'A', name: 'Thuê nồi', amount: 1);
    await repo.insert(storeId: 's1', batchId: 'B', name: 'thuê nồi', amount: 1);
    await repo.insertSplit(storeId: 's1', name: 'Công nấu', shares: {'A': 1, 'B': 1});
    await repo.insert(storeId: 's2', batchId: 'X', name: 'Cửa hàng khác', amount: 1);
    final names = await repo.quickNames('s1');
    expect(names.take(6), defaultExpenseNames);
    expect(names.skip(6).map((n) => n.toLowerCase()), ['thuê nồi']);
  });
}
