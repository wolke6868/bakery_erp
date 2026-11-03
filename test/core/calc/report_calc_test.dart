// Test GIỮ LẠI: báo cáo tháng (bước 6.1) – tháng của đợt (ngày giao dự kiến / ngày Hoàn thành theo
// giờ Việt Nam), tổng tháng = cộng lời / lỗ từng đợt, so sánh tháng trước, bánh bán chạy, 12 tháng.
import 'package:bakery_erp/core/calc/profit_calc.dart';
import 'package:bakery_erp/core/calc/purchase_calc.dart';
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:bakery_erp/core/calc/report_calc.dart';
import 'package:flutter_test/flutter_test.dart';

const nep = CalcIngredient(
  id: 'nep',
  name: 'Gạo nếp',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
);
const hanh = CalcIngredient(id: 'hanh', name: 'Hành', kind: IngredientKind.raw, baseUnit: 'g');
const calc = CalcData(
  ingredients: {'nep': nep, 'hanh': hanh},
  productRecipes: {
    'tet': [CalcComponent('nep', 500)],
    'u': [CalcComponent('nep', 200), CalcComponent('hanh', 10)],
  },
);

ProfitLine tet(int qty, {List<ProfitTopping> toppings = const []}) =>
    ProfitLine(productId: 'tet', productName: 'Bánh tét', unitPrice: 150000, quantity: qty, toppings: toppings);
ProfitLine u(int qty) => ProfitLine(productId: 'u', productName: 'Bánh ú', unitPrice: 20000, quantity: qty);

/// Đợt [id] với các đơn [orders], 1 phiếu nếp [nepPrice] đ, chi phí khác [expenses].
ReportBatch batch(
  String id, {
  required List<ProfitOrder> orders,
  ReportMonth? month,
  int nepKg = 0,
  int nepPrice = 0,
  int expenses = 0,
  bool completed = true,
  DateTime? date,
}) {
  final purchases = [
    if (nepKg > 0)
      ProfitPurchase(
        id: 'p$id',
        purchasedAt: DateTime.utc(2026, 1, 1),
        batchIds: [id],
        lines: [
          PurchaseLineInput(
            purchaseId: 'p$id',
            ingredientId: 'nep',
            quantity: nepKg.toDouble(),
            factor: 1000,
            totalPrice: nepPrice,
          ),
        ],
      ),
  ];
  final profit = calculateBatchProfit(
    calc: calc,
    batchId: id,
    orders: orders,
    purchases: purchases,
    need: (b, i) => 0,
    otherExpenses: expenses,
  );
  return ReportBatch(
    id: id,
    name: 'Đợt $id',
    completed: completed,
    month: month,
    profit: profit,
    orders: orders,
    sortDate: date,
  );
}

void main() {
  group('tháng của đợt', () {
    test('ưu tiên ngày giao dự kiến; không có thì ngày Hoàn thành; không có cả hai → null', () {
      expect(
        monthOfBatch(expectedDate: DateTime(2026, 2, 28), completedAtUtc: DateTime.utc(2026, 3, 5)),
        const ReportMonth(2026, 2),
      );
      expect(monthOfBatch(completedAtUtc: DateTime.utc(2026, 3, 5)), const ReportMonth(2026, 3));
      expect(monthOfBatch(), isNull);
    });

    test('ranh giới tháng theo giờ Việt Nam (UTC+7)', () {
      // 31/1 17:30 UTC = 1/2 00:30 giờ VN → tháng 2.
      expect(monthOfBatch(completedAtUtc: DateTime.utc(2026, 1, 31, 17, 30)), const ReportMonth(2026, 2));
      // 31/1 16:59 UTC = 31/1 23:59 giờ VN → tháng 1.
      expect(monthOfBatch(completedAtUtc: DateTime.utc(2026, 1, 31, 16, 59)), const ReportMonth(2026, 1));
      // Tháng hiện tại cũng theo giờ VN.
      expect(ReportMonth.current(DateTime.utc(2025, 12, 31, 18)), const ReportMonth(2026, 1));
    });

    test('tháng trước / sau qua năm', () {
      expect(const ReportMonth(2026, 1).previous, const ReportMonth(2025, 12));
      expect(const ReportMonth(2025, 12).next, const ReportMonth(2026, 1));
      expect(const ReportMonth(2026, 3).label, 'Tháng 3/2026');
    });
  });

  test('tổng tháng = cộng kết quả lời / lỗ từng đợt; bánh bán chạy; đợt tháng khác không tính', () {
    const feb = ReportMonth(2026, 2);
    final a = batch(
      'A',
      month: feb,
      orders: [
        ProfitOrder(isLate: false, lines: [tet(90)], paid: 5000000, due: 8500000),
        ProfitOrder(
          isLate: true,
          lines: [
            tet(
              10,
              toppings: const [ProfitTopping(toppingId: 'trung', name: 'Trứng muối', unitPrice: 10000, portions: 2)],
            ),
          ],
          due: 1700000,
        ),
      ],
      nepKg: 60,
      nepPrice: 1000000,
      expenses: 1000000,
      date: DateTime(2026, 2, 10),
    );
    final b = batch(
      'B',
      month: feb,
      orders: [
        ProfitOrder(isLate: false, lines: [u(200), tet(5)], due: 4750000),
      ],
      completed: false,
      date: DateTime(2026, 2, 1),
    );
    final other = batch(
      'C',
      month: const ReportMonth(2026, 3),
      orders: [
        ProfitOrder(isLate: false, lines: [tet(1)]),
      ],
    );
    final r = buildMonthReport(feb, [a, b, other]);

    // Đợt sắp theo ngày: B (1/2) trước A (10/2).
    expect(r.batches.map((x) => x.id), ['B', 'A']);
    // Doanh thu = 13.500.000 + 1.500.000 + 200.000 topping + 4.000.000 + 750.000.
    expect(r.revenue, a.profit.total.revenue + b.profit.total.revenue);
    expect(r.revenue, 19950000);
    expect(r.profit, a.profit.total.profit + b.profit.total.profit);
    expect(r.shopping, 1000000);
    expect(r.expenses, 1000000);
    expect(r.recipeCost, a.profit.recipeCost + b.profit.recipeCost);
    expect(r.waste, r.shopping - r.recipeCost);
    expect(r.paid, 5000000);
    expect(r.due, 8500000 + 1700000 + 4750000);
    expect((r.orderCount, r.itemCount), (3, 305));
    expect(r.pendingCount, 1);

    // Bánh bán chạy: Bánh ú 200 → Bánh tét 105; doanh thu không kể topping.
    expect(r.products.map((p) => (p.name, p.count, p.revenue)), [
      ('Bánh ú', 200, 4000000),
      ('Bánh tét', 105, 15750000),
    ]);
    expect(r.toppings.map((p) => (p.name, p.count, p.revenue)), [('Trứng muối', 20, 200000)]);

    // Cảnh báo gộp (không trùng): đợt B chưa mua gì (test chỉ đưa phiếu của từng đợt) → nếp + hành chưa có giá.
    expect(r.missingPrice, ['Gạo nếp', 'Hành']);
    expect(r.recipeCostComplete, isFalse);
  });

  test('so với tháng trước: %; tháng trước không có dữ liệu hoặc 0 → null; lỗ → lời', () {
    expect(changePercent(150, 100, hasPrevious: true), 50);
    expect(changePercent(50, 100, hasPrevious: true), -50);
    expect(changePercent(100, -200, hasPrevious: true), 150); // lỗ 200 → lời 100: tăng 150%
    expect(changePercent(100, 0, hasPrevious: true), isNull);
    expect(changePercent(100, 80, hasPrevious: false), isNull);
  });

  test('12 tháng gần nhất (mới nhất trước, kể cả tháng trống) + đợt chưa xác định tháng', () {
    final all = [
      batch(
        'A',
        month: const ReportMonth(2026, 2),
        orders: [
          ProfitOrder(isLate: false, lines: [tet(2)]),
        ],
      ),
      batch(
        'B',
        month: const ReportMonth(2025, 12),
        orders: [
          ProfitOrder(isLate: false, lines: [tet(1)]),
        ],
      ),
      batch(
        'X',
        orders: [
          ProfitOrder(isLate: false, lines: [tet(1)]),
        ],
      ),
    ];
    final list = recentMonths(const ReportMonth(2026, 2), all);
    expect(list.length, 12);
    expect(list.first.month, const ReportMonth(2026, 2));
    expect(list.last.month, const ReportMonth(2025, 3));
    expect(list[0].revenue, 300000);
    expect(list[1].batchCount, 0); // tháng 1/2026 trống
    expect(list[2].revenue, 150000);
    expect(undatedBatches(all).map((b) => b.id), ['X']);
  });
}
