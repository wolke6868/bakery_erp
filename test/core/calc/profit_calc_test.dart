// Test GIỮ LẠI: giá vốn & lời / lỗ của đợt (bước 5.3) – ví dụ bánh tét, giá tạm, chưa có giá,
// phiếu chung 2 đợt, chia Chính / Thêm khớp tổng.
import 'package:bakery_erp/core/calc/profit_calc.dart';
import 'package:bakery_erp/core/calc/purchase_calc.dart';
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:flutter_test/flutter_test.dart';

const nep = CalcIngredient(
  id: 'nep',
  name: 'Gạo nếp',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
  isPinned: true,
);
const dua = CalcIngredient(
  id: 'dua',
  name: 'Nước cốt dừa',
  kind: IngredientKind.raw,
  baseUnit: 'ml',
  purchaseUnit: 'lít',
  purchaseFactor: 1000,
);
const muoi = CalcIngredient(
  id: 'muoi',
  name: 'Muối',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
);
const la = CalcIngredient(
  id: 'la',
  name: 'Lá chuối',
  kind: IngredientKind.packaging,
  baseUnit: 'lá',
  purchaseUnit: 'bó',
  purchaseFactor: 50,
);
const day = CalcIngredient(
  id: 'day',
  name: 'Dây lạt',
  kind: IngredientKind.packaging,
  baseUnit: 'sợi',
  purchaseUnit: 'cuộn',
  purchaseFactor: 100,
);
const nepXao = CalcIngredient(id: 'nepxao', name: 'Nếp xào', kind: IngredientKind.semi, baseUnit: 'g', batchYield: 500);
const hanh = CalcIngredient(
  id: 'hanh',
  name: 'Hành phi',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
);

final calc = CalcData(
  ingredients: {
    for (final i in [nep, dua, muoi, la, day, nepXao, hanh]) i.id: i,
  },
  productRecipes: const {
    'tet': [CalcComponent('nepxao', 500), CalcComponent('la', 4), CalcComponent('day', 2)],
  },
  semiRecipes: const {
    'nepxao': [CalcComponent('nep', 500), CalcComponent('dua', 200), CalcComponent('muoi', 5)],
  },
);

ProfitOrder order(int qty, {bool late = false, int paid = 0, String product = 'tet'}) {
  final o = ProfitOrder(
    isLate: late,
    lines: [ProfitLine(productId: product, productName: 'Bánh tét nhân đậu', unitPrice: 150000, quantity: qty)],
    paid: paid,
  );
  return ProfitOrder(isLate: late, lines: o.lines, paid: paid, due: o.revenue - paid);
}

PurchaseLineInput line(String purchase, String ing, double qty, double factor, int price) =>
    PurchaseLineInput(purchaseId: purchase, ingredientId: ing, quantity: qty, factor: factor, totalPrice: price);

/// Lượng cần theo công thức cho [count] bánh tét (đơn vị gốc).
double tetNeed(String ingredientId, int count) =>
    {'nep': 500.0, 'dua': 200.0, 'muoi': 5.0, 'la': 4.0, 'day': 2.0}[ingredientId]! * count;

void main() {
  final day1 = DateTime.utc(2026, 1, 10);

  test('ví dụ bánh tét: GVCT, hao hụt (nếp dư 10 kg), lời / lỗ, chia Chính / Thêm khớp tổng', () {
    final purchase = ProfitPurchase(
      id: 'p1',
      purchasedAt: day1,
      batchIds: const ['A'],
      lines: [
        line('p1', 'nep', 60, 1000, 1000000),
        line('p1', 'dua', 20, 1000, 900000),
        line('p1', 'muoi', 1, 1000, 10000),
        line('p1', 'la', 8, 50, 400000),
        line('p1', 'day', 2, 100, 100000),
      ],
    );
    final p = calculateBatchProfit(
      calc: calc,
      batchId: 'A',
      orders: [order(90, paid: 5000000), order(10, late: true)],
      purchases: [purchase],
      need: (b, i) => b == 'A' ? tetNeed(i, 100) : 0,
      otherExpenses: 1000000,
    );

    // Doanh thu 100 × 150.000 = 15.000.000 (90 chính / 10 thêm).
    expect(p.main.revenue, 13500000);
    expect(p.late.revenue, 1500000);
    expect(p.total.revenue, 15000000);
    expect(p.paid, 5000000);
    expect(p.due, 10000000);

    // Tiền đi chợ 2.410.000; GVCT = 833.333,33 (50 kg nếp) + 900.000 + 5.000 + 400.000 + 100.000.
    expect(p.total.shopping, 2410000);
    expect(p.recipeCost, 2238333);
    expect(p.recipeCostComplete, isTrue);
    // Hao hụt / dư = 171.667 = nếp dư 10 kg (166.667) + muối dư 500 g (5.000).
    expect(p.waste, 171667);
    final nepRow = p.ingredients.firstWhere((r) => r.ingredient.id == 'nep');
    expect(nepRow.neededBase, closeTo(50000, 1e-6));
    expect(nepRow.boughtBase, closeTo(60000, 1e-6));
    expect(nepRow.diff, 166667);
    expect(p.ingredients.firstWhere((r) => r.ingredient.id == 'muoi').diff, 5000);
    expect(p.ingredients.firstWhere((r) => r.ingredient.id == 'la').diff, 0);

    // Chi phí khác 1.000.000. Lời = 15.000.000 − 2.410.000 − 1.000.000 = 11.590.000.
    expect(p.total.expenses, 1000000);
    expect(p.total.profit, 11590000);
    // Chia theo GVCT 90 / 10: đi chợ 2.169.000 / 241.000; chi phí 900.000 / 100.000.
    expect((p.main.shopping, p.late.shopping), (2169000, 241000));
    expect((p.main.expenses, p.late.expenses), (900000, 100000));
    expect(p.main.profit, 10431000);
    expect(p.late.profit, 1159000);
    expect(p.main.profit + p.late.profit, p.total.profit);
    expect(p.hasLate, isTrue);

    // Giá vốn 1 bánh ≈ 22.383 đ → lãi gộp 127.617 đ (85,1%).
    final tet = p.products.single;
    expect(tet.price, 150000);
    expect(tet.cost.cost, closeTo(22383.33, 0.01));
    expect(tet.grossProfit, 127617);
    expect(tet.marginPercent, closeTo(85.08, 0.01));
    expect(p.missingPrice, isEmpty);
    expect(p.temporaryPrice, isEmpty);
    expect(p.productsWithoutRecipe, isEmpty);
  });

  test('món chưa mua cho đợt → giá tạm lần mua gần nhất; chưa từng mua → Chưa có giá', () {
    final calc2 = CalcData(
      ingredients: calc.ingredients,
      productRecipes: const {
        'chung': [CalcComponent('nep', 100), CalcComponent('hanh', 10), CalcComponent('la', 2)],
      },
    );
    // Nếp mua 2 lần cho đợt KHÁC: giá gần nhất 20.000 đ/kg. Lá mua cho đợt A. Hành chưa từng mua.
    final purchases = [
      ProfitPurchase(
        id: 'old',
        purchasedAt: day1,
        batchIds: const ['B'],
        lines: [line('old', 'nep', 10, 1000, 150000)],
      ),
      ProfitPurchase(
        id: 'new',
        purchasedAt: day1.add(const Duration(days: 5)),
        batchIds: const ['B'],
        lines: [line('new', 'nep', 10, 1000, 200000)],
      ),
      ProfitPurchase(id: 'pa', purchasedAt: day1, batchIds: const ['A'], lines: [line('pa', 'la', 1, 50, 60000)]),
    ];
    final p = calculateBatchProfit(
      calc: calc2,
      batchId: 'A',
      orders: [order(10, product: 'chung')],
      purchases: purchases,
      need: (b, i) => 0,
      otherExpenses: 0,
    );
    final nepRow = p.ingredients.firstWhere((r) => r.ingredient.id == 'nep');
    expect(nepRow.source, PriceSource.latest);
    expect(nepRow.price!.perBase, closeTo(20, 1e-9)); // 20.000 đ/kg
    expect(nepRow.price!.date, day1.add(const Duration(days: 5)));
    expect(p.temporaryPrice.map((r) => r.ingredient.id), ['nep']);
    expect(p.missingPrice.map((i) => i.id), ['hanh']);
    expect(p.recipeCostComplete, isFalse);
    // GVCT = nếp 1.000 g × 20 + lá 20 × 1.200 (hành chưa có giá → không tính, có cảnh báo).
    expect(p.recipeCost, 20000 + 24000);
    expect(p.total.shopping, 60000);
    expect(p.ingredients.firstWhere((r) => r.ingredient.id == 'hanh').diff, isNull);
    expect(p.hasLate, isFalse);
  });

  test('phiếu chung 2 đợt: tiền + lượng chia theo lượng cần, đơn giá thực tế giống nhau', () {
    final purchase = ProfitPurchase(
      id: 'p',
      purchasedAt: day1,
      batchIds: const ['A', 'B'],
      lines: [line('p', 'nep', 75, 1000, 1500000)],
    );
    double need(String b, String i) => i == 'nep' ? (b == 'A' ? 50000 : 25000) : 0;
    final a = calculateBatchProfit(
      calc: calc,
      batchId: 'A',
      orders: [order(100)],
      purchases: [purchase],
      need: need,
      otherExpenses: 0,
    );
    final b = calculateBatchProfit(
      calc: calc,
      batchId: 'B',
      orders: [order(50)],
      purchases: [purchase],
      need: need,
      otherExpenses: 0,
    );
    expect(a.total.shopping, 1000000);
    expect(b.total.shopping, 500000);
    expect(a.ingredients.firstWhere((r) => r.ingredient.id == 'nep').price!.perBase, closeTo(20, 1e-9));
    expect(a.ingredients.firstWhere((r) => r.ingredient.id == 'nep').source, PriceSource.batch);
    // Dừa / muối / lá / dây chưa từng mua → chưa có giá, không tính bằng 0 im lặng.
    expect(a.missingPrice.map((i) => i.id).toSet(), {'dua', 'muoi', 'la', 'day'});
  });

  test('chia Chính / Thêm: lẻ dồn vào Chính; GVCT 0 → theo doanh thu; không có đơn thêm → hết vào Chính', () {
    expect(splitMainLate(100, 2, 1), (67, 33));
    expect(splitMainLate(1000, 0, 0), (1000, 0));
    expect(splitMainLate(1000, 1, 0), (1000, 0));
    // Bánh chưa có công thức → GVCT 0 → chia theo doanh thu 3 : 1.
    final p = calculateBatchProfit(
      calc: calc,
      batchId: 'A',
      orders: [
        order(30, product: 'x'),
        order(10, late: true, product: 'x'),
      ],
      purchases: const [],
      need: (b, i) => 0,
      otherExpenses: 1001,
    );
    expect((p.main.expenses, p.late.expenses), (751, 250));
    expect(p.productsWithoutRecipe, ['Bánh tét nhân đậu']);
  });

  test('giá vốn ước tính 1 bánh theo giá gần nhất; thiếu giá liệt kê', () {
    final prices = latestUnitPrices([
      ProfitPurchase(
        id: 'p',
        purchasedAt: day1,
        batchIds: const ['A'],
        lines: [line('p', 'nep', 60, 1000, 1000000), line('p', 'la', 8, 50, 400000)],
      ),
    ]);
    final e = estimateUnitCost(calc, prices, productId: 'tet');
    // 500 g nếp × 16,667 + 4 lá × 1.000 = 12.333,33; thiếu giá dừa, muối, dây.
    expect(e.cost, closeTo(12333.33, 0.01));
    expect(e.missing.map((i) => i.id).toSet(), {'dua', 'muoi', 'day'});
  });
}
