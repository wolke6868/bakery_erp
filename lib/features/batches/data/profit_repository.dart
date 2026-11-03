import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/profit_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/calc/report_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/calc_data_repository.dart';
import '../../../core/utils/vn_date.dart';
import '../../orders/data/order_repository.dart';
import '../../orders/models/order.dart';
import '../../purchases/data/purchase_repository.dart';
import '../../purchases/models/purchase.dart';
import '../../purchases/models/shopping.dart';
import '../models/batch.dart';

/// Cơ sở tính giá vốn ở chi tiết Bánh / Topping: công thức + đơn giá lần mua gần nhất.
class CostBasis {
  const CostBasis(this.calc, this.prices);
  final CalcData calc;
  final Map<String, PriceRef> prices;
}

/// Đơn (model app) → dữ liệu vào bộ tính lời / lỗ.
ProfitOrder profitOrderOf(Order o) => ProfitOrder(
  isLate: o.isLateAddition,
  paid: o.paidAmount,
  due: o.amountDue,
  lines: [
    for (final i in o.items)
      ProfitLine(
        productId: i.productId,
        productName: i.productName,
        unitPrice: i.unitPrice,
        quantity: i.quantity,
        toppings: [
          for (final t in i.toppings)
            ProfitTopping(toppingId: t.toppingId, name: t.toppingName, unitPrice: t.unitPrice, portions: t.portions),
        ],
      ),
  ],
);

/// Phiếu đi chợ (model app) → dữ liệu vào bộ tính.
ProfitPurchase profitPurchaseOf(Purchase p) => ProfitPurchase(
  id: p.id,
  purchasedAt: p.purchasedAt,
  batchIds: p.batchIds,
  lines: [for (final i in p.items) i.calcInput],
);

/// Giá vốn & lời / lỗ (bước 5.3) – chỉ ĐỌC, tính bằng lib/core/calc/profit_calc.dart.
class ProfitRepository {
  /// [db]: chỉ truyền khi test; bình thường dùng database chung của app.
  const ProfitRepository({this.db});

  final PowerSyncDatabase? db;
  PowerSyncDatabase get _database => db ?? appDb;

  /// Đọc nhiều bảng → khai báo đủ bảng cần theo dõi (CLAUDE.md): đơn + thanh toán, phiếu đi chợ,
  /// chi phí khác, công thức.
  static const watchedTables = [...PurchaseRepository.watchedTables, 'batch_expenses'];

  Future<_StoreData> _load(String storeId) async {
    final purchases = await PurchaseRepository(db: db).loadAll(storeId);
    final orders = await OrderRepository(db: db).loadAll(storeId);
    final calc = await loadCalcData(storeId, db: _database);
    final expenseRows = await _database.getAll(
      'SELECT batch_id, SUM(amount) AS total FROM batch_expenses WHERE store_id = ? GROUP BY batch_id',
      [storeId],
    );
    return _StoreData(
      calc: calc,
      orders: orders,
      purchases: [for (final p in purchases) profitPurchaseOf(p)],
      needs: BatchNeeds(calc, orders),
      expenses: {for (final r in expenseRows) r['batch_id'] as String: (r['total'] as num?)?.toInt() ?? 0},
    );
  }

  /// Lời / lỗ của 1 đợt.
  Future<BatchProfit> loadBatchProfit(String batchId, String storeId) async => (await _load(storeId)).profitOf(batchId);

  /// Tự cập nhật. LƯU Ý: luồng chỉ nghe được 1 lần – nghe trong State.
  Stream<BatchProfit> watchBatchProfit(String batchId, String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadBatchProfit(batchId, storeId));

  /// Lời / lỗ (tổng) của các đợt Hoàn thành: batchId → số tiền (âm = lỗ). Cho thẻ đợt ở tab Đợt bánh.
  Future<Map<String, int>> loadCompletedProfits(String storeId) async {
    final data = await _load(storeId);
    final rows = await _database.getAll('SELECT id FROM batches WHERE store_id = ? AND status = ?', [
      storeId,
      BatchStatus.completed.code,
    ]);
    return {for (final r in rows) r['id'] as String: data.profitOf(r['id'] as String).total.profit};
  }

  Stream<Map<String, int>> watchCompletedProfits(String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadCompletedProfits(storeId));

  /// Báo cáo tháng (bước 6.1): MỌI đợt của cửa hàng + lời / lỗ từng đợt (profit_calc) + tháng của đợt.
  Future<ReportData> loadReport(String storeId) async {
    final data = await _load(storeId);
    final rows = await _database.getAll('SELECT * FROM batches WHERE store_id = ?', [storeId]);
    final batches = {for (final r in rows) r['id'] as String: Batch.fromRow(r)};
    return ReportData(batches, [
      for (final b in batches.values)
        ReportBatch(
          id: b.id,
          name: b.name,
          completed: b.status == BatchStatus.completed,
          month: monthOfBatch(expectedDate: b.expectedDate, completedAtUtc: b.completedAt),
          sortDate: b.expectedDate ?? (b.completedAt == null ? null : vnNow(b.completedAt)),
          profit: data.profitOf(b.id),
          orders: data.validOrdersOf(b.id),
        ),
    ]);
  }

  /// Tự cập nhật (thêm 'batches' vì tháng phụ thuộc ngày giao / ngày Hoàn thành).
  /// LƯU Ý: luồng chỉ nghe được 1 lần – nghe trong State.
  Stream<ReportData> watchReport(String storeId) =>
      _database.onChange(watchedTables).asyncMap((_) => loadReport(storeId));

  /// Công thức + đơn giá lần mua gần nhất (chi tiết Bánh / Topping).
  Future<CostBasis> loadCostBasis(String storeId) async {
    final purchases = await PurchaseRepository(db: db).loadAll(storeId);
    return CostBasis(await loadCalcData(storeId, db: _database), latestUnitPrices(purchases.map(profitPurchaseOf)));
  }

  static const _costTables = [
    'purchases',
    'purchase_items',
    'ingredients',
    'product_ingredients',
    'topping_ingredients',
    'semi_components',
  ];

  Stream<CostBasis> watchCostBasis(String storeId) =>
      _database.onChange(_costTables).asyncMap((_) => loadCostBasis(storeId));
}

/// Dữ liệu báo cáo: đợt (để hiện chip màu / trạng thái) + đợt đã tính lời / lỗ.
class ReportData {
  const ReportData(this.batches, this.items);
  final Map<String, Batch> batches;
  final List<ReportBatch> items;
}

class _StoreData {
  const _StoreData({
    required this.calc,
    required this.orders,
    required this.purchases,
    required this.needs,
    required this.expenses,
  });

  final CalcData calc;
  final List<Order> orders;
  final List<ProfitPurchase> purchases;
  final BatchNeeds needs;
  final Map<String, int> expenses;

  /// Đơn HỢP LỆ của đợt.
  List<ProfitOrder> validOrdersOf(String batchId) => [
    for (final o in orders)
      if (o.batchId == batchId && o.status.isValid) profitOrderOf(o),
  ];

  BatchProfit profitOf(String batchId) => calculateBatchProfit(
    calc: calc,
    batchId: batchId,
    orders: validOrdersOf(batchId),
    purchases: purchases,
    need: needs.need,
    otherExpenses: expenses[batchId] ?? 0,
  );
}
