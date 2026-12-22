// DANH SÁCH CẦN MUA (bước 5.1) – ghép công thức (recipe_calc) + đơn hợp lệ của các đợt + mọi phiếu
// đi chợ (purchase_calc). Thuần Dart, không đọc database (dữ liệu nạp sẵn truyền vào).

import '../../../core/calc/purchase_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../orders/models/order.dart';
import 'purchase.dart';

/// Lượng cần theo đợt (đơn vị gốc) – tính 1 lần cho mỗi đợt, dùng lại.
class BatchNeeds {
  BatchNeeds(this.calc, List<Order> orders) {
    for (final o in orders) {
      if (o.batchId != null && o.status.isValid) _ordersOf.putIfAbsent(o.batchId!, () => []).add(o);
    }
  }

  final CalcData calc;
  final Map<String, List<Order>> _ordersOf = {};
  final Map<String, Map<String, double>> _cache = {};

  /// ingredientId → lượng cần (đơn vị gốc) của đợt: Nguyên liệu + Vật tư (bán thành phẩm đã bung).
  Map<String, double> of(String batchId) => _cache.putIfAbsent(batchId, () {
    final lines = [
      for (final o in _ordersOf[batchId] ?? const <Order>[])
        for (final i in o.items)
          CalcLine(
            i.productId,
            i.quantity,
            toppings: [for (final t in i.toppings) CalcToppingPortion(t.toppingId, t.portions)],
          ),
    ];
    final r = calculateRequirements(calc, lines: lines);
    return {
      for (final t in [...r.raw, ...r.packaging]) t.ingredient.id: t.quantity,
    };
  });

  double need(String batchId, String ingredientId) => of(batchId)[ingredientId] ?? 0;
}

/// 1 dòng của danh sách Cần mua.
class ShoppingRow {
  const ShoppingRow({required this.ingredient, required this.neededBase, required this.boughtBase, this.item});

  final CalcIngredient ingredient;

  /// Cần (đơn vị gốc) của các đợt gắn với phiếu.
  final double neededBase;

  /// Đã mua đã chia cho các đợt đó (mọi phiếu, kể cả phiếu đang mở).
  final double boughtBase;

  /// Dòng mua của PHIẾU ĐANG MỞ (null = chưa mua trong phiếu này).
  final PurchaseItem? item;

  double get remainingBase => remainingToBuy(neededBase, boughtBase);
  bool get isEnough => remainingBase <= 0;

  /// Gợi ý mua thêm theo đơn vị mua (làm tròn lên).
  int get suggested => suggestPurchaseQuantity(remainingBase, ingredient.purchaseFactor ?? 1);

  bool get boughtHere => item != null;
}

/// Danh sách Cần mua của 1 phiếu.
class ShoppingList {
  const ShoppingList({required this.raw, required this.packaging});

  /// Nguyên liệu (ghim đứng đầu, rồi tên) – rồi Vật tư. Không có bán thành phẩm.
  final List<ShoppingRow> raw;
  final List<ShoppingRow> packaging;

  List<ShoppingRow> get all => [...raw, ...packaging];

  /// "Đã mua X/Y món": X = món đã mua trong phiếu này, Y = số món trong danh sách.
  int get boughtCount => all.where((r) => r.boughtHere).length;
  int get rowCount => all.length;
}

/// Phần "đã mua đã chia" cho các đợt [batchIds] từ mọi phiếu có gắn ít nhất 1 đợt trong đó.
Map<String, Map<String, LineShare>> allocationFor(
  Iterable<String> batchIds,
  List<Purchase> purchases,
  BatchNeeds needs,
) {
  final set = batchIds.toSet();
  final relevant = purchases.where((p) => p.batchIds.any(set.contains)).toList();
  return allocatePurchases(relevant.expand((p) => p.items.map((i) => i.calcInput)), {
    for (final p in relevant) p.id: p.batchIds,
  }, needs.need);
}

/// Dựng danh sách Cần mua cho phiếu [current]: món các đợt của phiếu cần + món đã mua trong phiếu.
ShoppingList buildShoppingList({
  required Purchase current,
  required List<Purchase> purchases,
  required BatchNeeds needs,
}) {
  final batchIds = current.batchIds;
  final alloc = allocationFor(batchIds, purchases, needs);
  final ingredientIds = <String>{
    for (final b in batchIds) ...needs.of(b).keys,
    for (final i in current.items) i.ingredientId,
  };
  final rows = <ShoppingRow>[];
  for (final id in ingredientIds) {
    final ingredient = needs.calc.ingredients[id];
    if (ingredient == null || ingredient.kind == IngredientKind.semi) continue;
    rows.add(
      ShoppingRow(
        ingredient: ingredient,
        neededBase: batchIds.fold(0.0, (n, b) => n + needs.need(b, id)),
        boughtBase: batchIds.fold(0.0, (n, b) => n + (alloc[b]?[id]?.baseQuantity ?? 0)),
        item: current.itemOf(id),
      ),
    );
  }
  int byPinnedThenName(ShoppingRow a, ShoppingRow b) {
    if (a.ingredient.isPinned != b.ingredient.isPinned) return a.ingredient.isPinned ? -1 : 1;
    return compareVietnamese(a.ingredient.name, b.ingredient.name);
  }

  return ShoppingList(
    raw: rows.where((r) => r.ingredient.kind == IngredientKind.raw).toList()..sort(byPinnedThenName),
    packaging: rows.where((r) => r.ingredient.kind == IngredientKind.packaging).toList()..sort(byPinnedThenName),
  );
}

/// Phiếu gắn với 1 đợt + tiền đã chia cho đợt đó.
class BatchPurchaseShare {
  const BatchPurchaseShare(this.purchase, this.amount);
  final Purchase purchase;
  final int amount;
}

/// Đi chợ của 1 đợt: các phiếu gắn đợt (mới nhất trước) + tiền chia cho đợt + số món còn thiếu.
class BatchShopping {
  const BatchShopping({required this.shares, required this.missingCount, this.toBuy = const []});

  final List<BatchPurchaseShare> shares;

  /// Số món Nguyên liệu / Vật tư đợt này còn cần mua (sau mọi phiếu đã chia).
  final int missingCount;

  /// Món còn cần mua: lượng CÒN CẦN theo đơn vị gốc (gửi tổng kết đợt – bước 6.2).
  final List<MaterialTotal> toBuy;

  int get total => shares.fold(0, (n, s) => n + s.amount);
}

BatchShopping buildBatchShopping({
  required String batchId,
  required List<Purchase> purchases,
  required BatchNeeds needs,
}) {
  final mine = purchases.where((p) => p.batchIds.contains(batchId)).toList()
    ..sort((a, b) => b.purchasedAt.compareTo(a.purchasedAt));
  final shares = [
    for (final p in mine)
      BatchPurchaseShare(
        p,
        p.items.fold(
          0,
          (n, i) =>
              n +
              (splitPurchaseLine(i.calcInput, p.batchIds, (b) => needs.need(b, i.ingredientId))[batchId]?.amount ?? 0),
        ),
      ),
  ];
  final alloc = allocationFor([batchId], purchases, needs)[batchId] ?? const {};
  final toBuy = <MaterialTotal>[
    for (final e in needs.of(batchId).entries)
      if (needs.calc.ingredients[e.key] case final ingredient? when ingredient.kind != IngredientKind.semi)
        if (remainingToBuy(e.value, alloc[e.key]?.baseQuantity ?? 0) case final left when left > 0)
          MaterialTotal(ingredient, left),
  ];
  return BatchShopping(shares: shares, missingCount: toBuy.length, toBuy: toBuy);
}
