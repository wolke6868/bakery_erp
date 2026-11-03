// GIÁ VỐN & LỜI / LỖ (bước 5.3) – hàm thuần, không phụ thuộc giao diện / database.
// Dùng recipe_calc (lượng cần theo công thức), purchase_calc (chia phiếu cho đợt), order_calc (tiền đơn).
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.6):
// - Doanh thu đợt = tổng giá trị đơn HỢP LỆ (tách Đơn chính / Đơn đặt thêm), kèm Đã thu / Còn phải thu.
// - Lời / lỗ = Doanh thu − Tiền đi chợ đã chia cho đợt − Chi phí khác của đợt.
// - Giá vốn công thức (GVCT) = Σ lượng cần theo công thức (bánh + topping, bung bán thành phẩm,
//   chỉ đơn hợp lệ) × đơn giá thực tế.
// - Đơn giá thực tế (cho 1 đơn vị gốc) của 1 nguyên liệu cho 1 đợt = tiền đi chợ đã chia cho đợt ÷
//   lượng đã chia cho đợt. Chưa mua cho đợt → đơn giá lần mua GẦN NHẤT của cửa hàng ("giá tạm").
//   Chưa từng mua → "Chưa có giá" (liệt kê, KHÔNG tính bằng 0 im lặng).
// - Hao hụt / dư = Tiền đi chợ đã chia − GVCT (dương = mua dư; âm = mua thiếu so với công thức).
// - Tiền đi chợ + Chi phí khác chia cho Đơn chính / Đặt thêm theo tỷ lệ GVCT từng nhóm (tổng khớp
//   đúng, phần lẻ dồn vào Đơn chính). GVCT = 0 → chia theo doanh thu.
// - "Tạm tính" cho tới khi đợt Hoàn thành (giao diện lo).
// - Không làm tròn khi tính; chỉ làm tròn khi hiển thị / ra tiền nguyên.

import 'order_calc.dart';
import 'purchase_calc.dart';
import 'recipe_calc.dart';

const _eps = 1e-6;

// ---------------------------------------------------------------------------
// Dữ liệu vào
// ---------------------------------------------------------------------------

/// Topping trên 1 dòng bánh: [portions] phần cho MỖI bánh, [unitPrice] giá 1 phần lúc đặt.
class ProfitTopping {
  const ProfitTopping({required this.toppingId, required this.name, required this.unitPrice, required this.portions});
  final String toppingId;
  final String name;
  final int unitPrice;
  final int portions;
}

/// 1 dòng bánh của đơn (ảnh chụp tên + giá lúc đặt).
class ProfitLine {
  const ProfitLine({
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    this.toppings = const [],
  });

  final String productId;
  final String productName;
  final int unitPrice;
  final int quantity;
  final List<ProfitTopping> toppings;

  OrderLineCharge get charge => OrderLineCharge(
    quantity: quantity,
    unitPrice: unitPrice,
    toppings: [for (final t in toppings) ToppingCharge(t.unitPrice, t.portions)],
  );

  CalcLine get calcLine =>
      CalcLine(productId, quantity, toppings: [for (final t in toppings) CalcToppingPortion(t.toppingId, t.portions)]);
}

/// 1 đơn HỢP LỆ của đợt.
class ProfitOrder {
  const ProfitOrder({required this.isLate, required this.lines, this.paid = 0, this.due = 0});

  /// Đơn đặt thêm.
  final bool isLate;
  final List<ProfitLine> lines;

  /// Đã thu / còn phải thu của đơn (order.paidAmount / order.amountDue).
  final int paid;
  final int due;

  int get revenue => orderTotal(lines.map((l) => l.charge));
}

/// 1 phiếu đi chợ: ngày mua, các đợt gắn, dòng mua.
class ProfitPurchase {
  const ProfitPurchase({required this.id, required this.purchasedAt, required this.batchIds, required this.lines});
  final String id;
  final DateTime purchasedAt;
  final List<String> batchIds;
  final List<PurchaseLineInput> lines;
}

// ---------------------------------------------------------------------------
// Đơn giá
// ---------------------------------------------------------------------------

enum PriceSource {
  /// Mua cho chính đợt này (tiền đã chia ÷ lượng đã chia).
  batch,

  /// Giá tạm: đơn giá lần mua gần nhất của cửa hàng.
  latest,

  /// Chưa từng mua → chưa có giá.
  none,
}

/// Đơn giá cho 1 ĐƠN VỊ GỐC (đ/g, đ/ml, đ/lá…).
class PriceRef {
  const PriceRef(this.perBase, {this.source = PriceSource.latest, this.date});
  final double perBase;
  final PriceSource source;

  /// Ngày mua của phiếu cho giá tạm.
  final DateTime? date;
}

/// Đơn giá lần mua GẦN NHẤT của mỗi nguyên liệu (cả cửa hàng). Cùng ngày → dòng đứng sau thắng.
Map<String, PriceRef> latestUnitPrices(Iterable<ProfitPurchase> purchases) {
  final result = <String, PriceRef>{};
  final sorted = [...purchases]..sort((a, b) => a.purchasedAt.compareTo(b.purchasedAt));
  for (final p in sorted) {
    for (final l in p.lines) {
      if (l.baseQuantity <= _eps) continue;
      result[l.ingredientId] = PriceRef(l.totalPrice / l.baseQuantity, date: p.purchasedAt);
    }
  }
  return result;
}

/// Giá vốn nguyên liệu của 1 kết quả công thức theo bảng giá [priceOf].
class CostEstimate {
  const CostEstimate({required this.cost, required this.missing, required this.temporary});

  /// Σ lượng × đơn giá của các nguyên liệu CÓ giá (chưa làm tròn).
  final double cost;

  /// Nguyên liệu / vật tư cần mà chưa có giá (không tính vào [cost]).
  final List<CalcIngredient> missing;

  /// Nguyên liệu dùng giá tạm (lần mua gần nhất).
  final List<CalcIngredient> temporary;

  bool get complete => missing.isEmpty;
}

CostEstimate costOf(CalcResult r, PriceRef? Function(String ingredientId) priceOf) {
  var cost = 0.0;
  final missing = <CalcIngredient>[];
  final temporary = <CalcIngredient>[];
  for (final t in [...r.raw, ...r.packaging]) {
    if (t.quantity <= _eps) continue;
    final p = priceOf(t.ingredient.id);
    if (p == null) {
      missing.add(t.ingredient);
      continue;
    }
    cost += t.quantity * p.perBase;
    if (p.source == PriceSource.latest) temporary.add(t.ingredient);
  }
  return CostEstimate(cost: cost, missing: missing, temporary: temporary);
}

/// Giá vốn ước tính cho 1 BÁNH [productId] hoặc 1 PHẦN topping [toppingId] (chi tiết Bánh / Topping),
/// theo đơn giá lần mua gần nhất [prices].
CostEstimate estimateUnitCost(CalcData data, Map<String, PriceRef> prices, {String? productId, String? toppingId}) =>
    costOf(calculateRequirements(data, products: {?productId: 1}, toppings: {?toppingId: 1}), (id) => prices[id]);

// ---------------------------------------------------------------------------
// Lời / lỗ của 1 đợt
// ---------------------------------------------------------------------------

/// 1 cột của bảng lời / lỗ (Đơn chính / Đặt thêm / Tổng).
class ProfitColumn {
  const ProfitColumn({required this.revenue, required this.shopping, required this.expenses});
  final int revenue;
  final int shopping;
  final int expenses;
  int get profit => revenue - shopping - expenses;
}

/// 1 nguyên liệu trong bảng "Hao hụt / dư".
class IngredientCost {
  const IngredientCost({
    required this.ingredient,
    required this.neededBase,
    required this.boughtBase,
    required this.spent,
    required this.price,
  });

  final CalcIngredient ingredient;

  /// Cần theo công thức (đơn vị gốc).
  final double neededBase;

  /// Đã mua đã chia cho đợt (đơn vị gốc).
  final double boughtBase;

  /// Tiền đi chợ đã chia cho đợt.
  final int spent;

  /// Đơn giá dùng để tính (null = chưa có giá).
  final PriceRef? price;

  PriceSource get source => price?.source ?? PriceSource.none;

  /// Giá vốn theo công thức (null = chưa có giá).
  double? get recipeCost => price == null ? null : neededBase * price!.perBase;

  /// Chênh lệch = tiền đã chia − giá vốn công thức (dương = mua dư). null = chưa có giá.
  int? get diff => recipeCost == null ? null : spent - recipeCost!.round();
}

/// Giá vốn 1 bánh / 1 phần topping trong đợt.
class UnitCostRow {
  const UnitCostRow({
    required this.id,
    required this.name,
    required this.price,
    required this.cost,
    required this.hasRecipe,
  });

  final String id;
  final String name;

  /// Giá bán trung bình trong đợt (bánh: không kể topping; topping: giá 1 phần).
  final int price;

  final CostEstimate cost;

  /// Có công thức (topping không có công thức = chỉ cộng tiền, bình thường).
  final bool hasRecipe;

  int get grossProfit => price - cost.cost.round();

  /// % lãi gộp trên giá bán (null nếu giá 0).
  double? get marginPercent => price > 0 ? grossProfit * 100 / price : null;
}

/// Kết quả lời / lỗ của 1 đợt.
class BatchProfit {
  const BatchProfit({
    required this.main,
    required this.late,
    required this.paid,
    required this.due,
    required this.recipeCost,
    required this.recipeCostComplete,
    required this.ingredients,
    required this.products,
    required this.toppings,
    required this.missingPrice,
    required this.temporaryPrice,
    required this.productsWithoutRecipe,
    required this.issues,
    required this.hasLate,
  });

  final ProfitColumn main;
  final ProfitColumn late;

  ProfitColumn get total => ProfitColumn(
    revenue: main.revenue + late.revenue,
    shopping: main.shopping + late.shopping,
    expenses: main.expenses + late.expenses,
  );

  /// Đã thu / còn phải thu (đơn hợp lệ).
  final int paid;
  final int due;

  /// GVCT của đợt (làm tròn đồng); chỉ gồm nguyên liệu có giá.
  final int recipeCost;

  /// false nếu có nguyên liệu chưa có giá (GVCT thiếu).
  final bool recipeCostComplete;

  /// Hao hụt / dư = tiền đi chợ − GVCT.
  int get waste => total.shopping - recipeCost;

  /// Bảng từng nguyên liệu (ghim đứng đầu rồi theo tên – giao diện sắp bằng sortPinnedThenName).
  final List<IngredientCost> ingredients;
  final List<UnitCostRow> products;
  final List<UnitCostRow> toppings;

  /// Cảnh báo: chưa có giá / giá tạm / bánh chưa có công thức / lỗi công thức (bán thành phẩm…).
  final List<CalcIngredient> missingPrice;
  final List<IngredientCost> temporaryPrice;
  final List<String> productsWithoutRecipe;
  final List<CalcIssue> issues;

  /// Có đơn đặt thêm → hiện 3 cột; không → chỉ cột Tổng.
  final bool hasLate;
}

/// Chia [total] cho (chính, thêm) theo trọng số; phần lẻ dồn vào Đơn chính. Trọng số 0 → tất cả vào chính.
(int, int) splitMainLate(int total, double mainWeight, double lateWeight) {
  final sum = mainWeight + lateWeight;
  if (sum <= _eps || lateWeight <= _eps) return (total, 0);
  final late = (total * lateWeight / sum + _eps).floor();
  return (total - late, late);
}

/// Tính lời / lỗ của đợt [batchId].
/// - [orders]: các đơn HỢP LỆ của đợt.
/// - [purchases]: MỌI phiếu của cửa hàng (để chia phiếu chung nhiều đợt + lấy giá tạm).
/// - [need]: (đợt, nguyên liệu) → lượng cần theo công thức của MỌI đợt (để chia phiếu chung).
/// - [otherExpenses]: tổng chi phí khác của đợt.
BatchProfit calculateBatchProfit({
  required CalcData calc,
  required String batchId,
  required List<ProfitOrder> orders,
  required List<ProfitPurchase> purchases,
  required double Function(String batchId, String ingredientId) need,
  required int otherExpenses,
}) {
  // 1. Lượng cần theo công thức: cả đợt + từng nhóm.
  List<CalcLine> linesOf(Iterable<ProfitOrder> os) => [
    for (final o in os)
      for (final l in o.lines) l.calcLine,
  ];
  final mainOrders = orders.where((o) => !o.isLate).toList();
  final lateOrders = orders.where((o) => o.isLate).toList();
  final all = calculateRequirements(calc, lines: linesOf(orders));
  final mainReq = calculateRequirements(calc, lines: linesOf(mainOrders));
  final lateReq = calculateRequirements(calc, lines: linesOf(lateOrders));

  // 2. Tiền + lượng đi chợ đã chia cho đợt (mọi phiếu có gắn đợt này).
  final mine = purchases.where((p) => p.batchIds.contains(batchId)).toList();
  final alloc =
      allocatePurchases(mine.expand((p) => p.lines), {for (final p in mine) p.id: p.batchIds}, need)[batchId] ??
      const <String, LineShare>{};
  final shoppingTotal = alloc.values.fold(0, (n, s) => n + s.amount);

  // 3. Đơn giá: mua cho đợt → giá thực tế; chưa → giá tạm gần nhất; chưa từng mua → null.
  final latest = latestUnitPrices(purchases);
  PriceRef? priceOf(String id) {
    final s = alloc[id];
    if (s != null && s.baseQuantity > _eps) return PriceRef(s.amount / s.baseQuantity, source: PriceSource.batch);
    final l = latest[id];
    return l == null ? null : PriceRef(l.perBase, source: PriceSource.latest, date: l.date);
  }

  final allCost = costOf(all, priceOf);
  final mainCost = costOf(mainReq, priceOf).cost;
  final lateCost = costOf(lateReq, priceOf).cost;

  // 4. Bảng từng nguyên liệu: cần theo công thức ∪ đã mua cho đợt.
  final needed = {
    for (final t in [...all.raw, ...all.packaging]) t.ingredient.id: t.quantity,
  };
  final ingredientRows = <IngredientCost>[
    for (final id in {...needed.keys, ...alloc.keys})
      if (calc.ingredients[id] case final ing?)
        IngredientCost(
          ingredient: ing,
          neededBase: needed[id] ?? 0,
          boughtBase: alloc[id]?.baseQuantity ?? 0,
          spent: alloc[id]?.amount ?? 0,
          price: priceOf(id),
        ),
  ];

  // 5. Chia tiền đi chợ + chi phí khác cho Chính / Thêm theo GVCT (GVCT 0 → theo doanh thu).
  final mainRevenue = mainOrders.fold(0, (n, o) => n + o.revenue);
  final lateRevenue = lateOrders.fold(0, (n, o) => n + o.revenue);
  final byCost = mainCost + lateCost > _eps;
  final wMain = byCost ? mainCost : mainRevenue.toDouble();
  final wLate = byCost ? lateCost : lateRevenue.toDouble();
  final (shopMain, shopLate) = splitMainLate(shoppingTotal, wMain, wLate);
  final (expMain, expLate) = splitMainLate(otherExpenses, wMain, wLate);

  // 6. Giá vốn mỗi bánh / mỗi phần topping (giá bán trung bình trong đợt).
  final productCount = <String, int>{};
  final productMoney = <String, int>{};
  final productName = <String, String>{};
  final toppingPortions = <String, int>{};
  final toppingMoney = <String, int>{};
  final toppingName = <String, String>{};
  for (final o in orders) {
    for (final l in o.lines) {
      productCount[l.productId] = (productCount[l.productId] ?? 0) + l.quantity;
      productMoney[l.productId] = (productMoney[l.productId] ?? 0) + l.quantity * l.unitPrice;
      productName.putIfAbsent(l.productId, () => l.productName);
      for (final t in l.toppings) {
        final portions = t.portions * l.quantity;
        toppingPortions[t.toppingId] = (toppingPortions[t.toppingId] ?? 0) + portions;
        toppingMoney[t.toppingId] = (toppingMoney[t.toppingId] ?? 0) + portions * t.unitPrice;
        toppingName.putIfAbsent(t.toppingId, () => t.name);
      }
    }
  }
  bool hasProductRecipe(String id) => (calc.productRecipes[id] ?? const []).isNotEmpty;
  final products = [
    for (final id in productCount.keys)
      if (productCount[id]! > 0)
        UnitCostRow(
          id: id,
          name: productName[id]!,
          price: (productMoney[id]! / productCount[id]!).round(),
          cost: costOf(calculateRequirements(calc, products: {id: 1}), priceOf),
          hasRecipe: hasProductRecipe(id),
        ),
  ];
  final toppings = [
    for (final id in toppingPortions.keys)
      if (toppingPortions[id]! > 0)
        UnitCostRow(
          id: id,
          name: toppingName[id]!,
          price: (toppingMoney[id]! / toppingPortions[id]!).round(),
          cost: costOf(calculateRequirements(calc, toppings: {id: 1}), priceOf),
          hasRecipe: (calc.toppingRecipes[id] ?? const []).isNotEmpty,
        ),
  ];

  return BatchProfit(
    main: ProfitColumn(revenue: mainRevenue, shopping: shopMain, expenses: expMain),
    late: ProfitColumn(revenue: lateRevenue, shopping: shopLate, expenses: expLate),
    paid: orders.fold(0, (n, o) => n + o.paid),
    due: orders.fold(0, (n, o) => n + o.due),
    recipeCost: allCost.cost.round(),
    recipeCostComplete: allCost.complete,
    ingredients: ingredientRows,
    products: products,
    toppings: toppings,
    missingPrice: allCost.missing,
    temporaryPrice: [
      for (final r in ingredientRows)
        if (r.source == PriceSource.latest && r.neededBase > _eps) r,
    ],
    productsWithoutRecipe: [
      for (final p in products)
        if (!p.hasRecipe) p.name,
    ],
    issues: all.issues,
    hasLate: lateOrders.isNotEmpty,
  );
}
