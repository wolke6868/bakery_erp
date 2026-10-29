// BỘ TÍNH CÔNG THỨC (hàm thuần, không phụ thuộc giao diện hay database).
// Lõi tính toán cho Thử tính, Cần mua (Đi chợ) và giá vốn (Lời/lỗ).
//
// Quy tắc (CLAUDE.md 4.2):
// - Công thức bánh: định lượng cho 1 CÁI BÁNH, theo đơn vị gốc của nguyên liệu.
// - Công thức topping: định lượng cho 1 PHẦN. Tổng phần = số phần mỗi bánh × số bánh.
//   Topping không có công thức = chỉ cộng tiền (không phải lỗi).
// - Bán thành phẩm (semi): công thức theo 1 MẺ + "1 mẻ ra" (batchYield, theo đơn vị gốc
//   của nó). Chỉ 1 cấp: thành phần là Nguyên liệu hoặc Vật tư.
// - Khi tính tổng, bán thành phẩm được BUNG ra nguyên liệu thô theo tỷ lệ
//   lượng cần / batchYield.
// - KHÔNG làm tròn khi tính; chỉ làm tròn khi hiển thị.
// - Thiếu dữ liệu (bán thành phẩm chưa có công thức, thiếu "1 mẻ ra", nguyên liệu
//   không tồn tại, lồng bán thành phẩm) → báo vào [CalcResult.issues], không bỏ qua im lặng.

import '../utils/vietnamese_text.dart';

/// Loại nguyên liệu (cột ingredients.kind).
enum IngredientKind {
  raw('raw', 'Nguyên liệu'),
  packaging('packaging', 'Vật tư'),
  semi('semi', 'Bán thành phẩm');

  const IngredientKind(this.code, this.label);

  /// Giá trị lưu trong database.
  final String code;

  /// Tên hiển thị tiếng Việt.
  final String label;

  static IngredientKind fromCode(String? code) =>
      values.firstWhere((k) => k.code == code, orElse: () => IngredientKind.raw);
}

/// Thông tin nguyên liệu cần cho việc tính.
class CalcIngredient {
  const CalcIngredient({
    required this.id,
    required this.name,
    required this.kind,
    required this.baseUnit,
    this.purchaseUnit,
    this.purchaseFactor,
    this.batchYield,
    this.isPinned = false,
  });

  final String id;
  final String name;
  final IngredientKind kind;
  final String baseUnit;

  /// Nguyên liệu chính (ghim): đứng đầu, in đậm trong bảng tổng (chỉ ảnh hưởng hiển thị).
  final bool isPinned;

  /// Đơn vị mua + hệ số (Nguyên liệu / Vật tư). Bán thành phẩm: null.
  final String? purchaseUnit;
  final double? purchaseFactor;

  /// Bán thành phẩm: 1 mẻ ra bao nhiêu (theo đơn vị gốc). Loại khác: null.
  final double? batchYield;
}

/// Một dòng công thức: [ingredientId] với [quantity] theo đơn vị gốc của nó
/// (cho 1 bánh, hoặc cho 1 mẻ nếu là công thức bán thành phẩm).
class CalcComponent {
  const CalcComponent(this.ingredientId, this.quantity);
  final String ingredientId;
  final double quantity;
}

/// Toàn bộ dữ liệu công thức của 1 cửa hàng.
class CalcData {
  const CalcData({
    required this.ingredients,
    this.productRecipes = const {},
    this.semiRecipes = const {},
    this.toppingRecipes = const {},
  });

  final Map<String, CalcIngredient> ingredients;

  /// productId → công thức cho 1 bánh.
  final Map<String, List<CalcComponent>> productRecipes;

  /// semiId → công thức cho 1 mẻ.
  final Map<String, List<CalcComponent>> semiRecipes;

  /// toppingId → công thức cho 1 phần topping (không có = topping chỉ cộng tiền).
  final Map<String, List<CalcComponent>> toppingRecipes;
}

/// Topping trên 1 dòng bánh: [portionsPerItem] phần cho MỖI cái bánh.
class CalcToppingPortion {
  const CalcToppingPortion(this.toppingId, this.portionsPerItem);
  final String toppingId;
  final num portionsPerItem;
}

/// Một dòng bánh (ví dụ 1 dòng trong đơn): [count] cái [productId], mỗi cái kèm [toppings].
/// Tổng phần topping = số phần mỗi bánh × số bánh.
class CalcLine {
  const CalcLine(this.productId, this.count, {this.toppings = const []});
  final String productId;
  final num count;
  final List<CalcToppingPortion> toppings;
}

/// Tổng 1 nguyên liệu / vật tư.
class MaterialTotal {
  const MaterialTotal(this.ingredient, this.quantity);

  final CalcIngredient ingredient;

  /// Tổng theo đơn vị gốc (chưa làm tròn).
  final double quantity;

  /// Quy ra đơn vị mua (chưa làm tròn). null nếu không có hệ số.
  double? get purchaseQuantity {
    final factor = ingredient.purchaseFactor;
    if (factor == null || factor <= 0 || ingredient.purchaseUnit == null) return null;
    return quantity / factor;
  }
}

/// Bán thành phẩm cần làm.
class SemiTotal {
  const SemiTotal(this.ingredient, this.quantity);

  final CalcIngredient ingredient;

  /// Tổng lượng cần, theo đơn vị gốc của bán thành phẩm (chưa làm tròn).
  final double quantity;

  /// Số mẻ cần làm (chưa làm tròn). null nếu thiếu "1 mẻ ra".
  double? get batches {
    final y = ingredient.batchYield;
    return (y == null || y <= 0) ? null : quantity / y;
  }
}

/// Các loại vấn đề dữ liệu khi tính.
enum CalcIssueKind {
  /// Bán thành phẩm chưa có công thức mẻ → không bung được ra nguyên liệu thô.
  semiWithoutRecipe,

  /// Bán thành phẩm thiếu "1 mẻ ra bao nhiêu".
  semiWithoutYield,

  /// Công thức trỏ tới nguyên liệu không còn tồn tại.
  unknownIngredient,

  /// Thành phần của bán thành phẩm lại là bán thành phẩm (không cho lồng).
  nestedSemi,
}

class CalcIssue {
  const CalcIssue(this.kind, this.name);
  final CalcIssueKind kind;

  /// Tên bán thành phẩm / nguyên liệu liên quan.
  final String name;

  String get message => switch (kind) {
        CalcIssueKind.semiWithoutRecipe =>
          'Bán thành phẩm "$name" chưa có công thức mẻ – chưa tính được nguyên liệu để làm nó.',
        CalcIssueKind.semiWithoutYield =>
          'Bán thành phẩm "$name" chưa có "1 mẻ ra bao nhiêu" – chưa tính được.',
        CalcIssueKind.unknownIngredient =>
          'Công thức có nguyên liệu không còn tồn tại ($name).',
        CalcIssueKind.nestedSemi =>
          'Công thức mẻ của "$name" có bán thành phẩm khác (không cho lồng) – đã bỏ dòng đó.',
      };

  @override
  bool operator ==(Object other) => other is CalcIssue && other.kind == kind && other.name == name;

  @override
  int get hashCode => Object.hash(kind, name);
}

/// Kết quả tính.
class CalcResult {
  const CalcResult({
    required this.raw,
    required this.packaging,
    required this.semis,
    required this.issues,
  });

  /// Nguyên liệu thô (đã bung bán thành phẩm), sắp xếp theo tên.
  final List<MaterialTotal> raw;

  /// Vật tư, sắp xếp theo tên.
  final List<MaterialTotal> packaging;

  /// Bán thành phẩm cần làm, sắp xếp theo tên.
  final List<SemiTotal> semis;

  /// Vấn đề dữ liệu (không bỏ qua im lặng).
  final List<CalcIssue> issues;

  bool get isEmpty => raw.isEmpty && packaging.isEmpty && semis.isEmpty;
}

/// Tính tổng nguyên liệu cho các bánh ([products]: productId → số bánh) và/hoặc
/// lượng bán thành phẩm cần làm trực tiếp ([semis]: semiId → lượng theo đơn vị gốc).
///
/// [lines]: các dòng bánh kèm topping (dùng cho đơn hàng / đợt bánh).
/// [products]: cách viết gọn khi không có topping (productId → số bánh).
/// [toppings]: số phần topping tính riêng (toppingId → số phần), dùng cho Thử tính của topping.
CalcResult calculateRequirements(
  CalcData data, {
  List<CalcLine> lines = const [],
  Map<String, num> products = const {},
  Map<String, num> toppings = const {},
  Map<String, num> semis = const {},
}) {
  final materials = <String, double>{};
  final semiNeeds = <String, double>{};
  final issues = <CalcIssue>{};

  void addNeed(String ingredientId, double quantity) {
    final ingredient = data.ingredients[ingredientId];
    if (ingredient == null) {
      issues.add(CalcIssue(CalcIssueKind.unknownIngredient, ingredientId));
      return;
    }
    if (ingredient.kind == IngredientKind.semi) {
      semiNeeds[ingredientId] = (semiNeeds[ingredientId] ?? 0) + quantity;
    } else {
      materials[ingredientId] = (materials[ingredientId] ?? 0) + quantity;
    }
  }

  void addProduct(String productId, num count) {
    if (count <= 0) return;
    for (final c in data.productRecipes[productId] ?? const <CalcComponent>[]) {
      addNeed(c.ingredientId, c.quantity * count);
    }
  }

  void addTopping(String toppingId, num portions) {
    if (portions <= 0) return;
    // Topping không có công thức = chỉ cộng tiền, không tốn nguyên liệu (không phải lỗi).
    for (final c in data.toppingRecipes[toppingId] ?? const <CalcComponent>[]) {
      addNeed(c.ingredientId, c.quantity * portions);
    }
  }

  // 1. Công thức bánh × số bánh; topping = số phần mỗi bánh × số bánh.
  for (final line in lines) {
    addProduct(line.productId, line.count);
    if (line.count <= 0) continue;
    for (final t in line.toppings) {
      addTopping(t.toppingId, t.portionsPerItem * line.count);
    }
  }
  products.forEach(addProduct);

  // 2. Topping tính riêng theo số phần.
  toppings.forEach(addTopping);

  // 3. Bán thành phẩm cần làm trực tiếp.
  semis.forEach((semiId, quantity) {
    if (quantity > 0) addNeed(semiId, quantity.toDouble());
  });

  // 4. Bung bán thành phẩm (1 cấp) ra nguyên liệu thô / vật tư.
  semiNeeds.forEach((semiId, quantity) {
    final semi = data.ingredients[semiId]!;
    final recipe = data.semiRecipes[semiId] ?? const <CalcComponent>[];
    final batchYield = semi.batchYield;
    if (batchYield == null || batchYield <= 0) {
      issues.add(CalcIssue(CalcIssueKind.semiWithoutYield, semi.name));
      return;
    }
    if (recipe.isEmpty) {
      issues.add(CalcIssue(CalcIssueKind.semiWithoutRecipe, semi.name));
      return;
    }
    final batches = quantity / batchYield;
    for (final c in recipe) {
      final component = data.ingredients[c.ingredientId];
      if (component == null) {
        issues.add(CalcIssue(CalcIssueKind.unknownIngredient, c.ingredientId));
      } else if (component.kind == IngredientKind.semi) {
        issues.add(CalcIssue(CalcIssueKind.nestedSemi, semi.name));
      } else {
        materials[c.ingredientId] = (materials[c.ingredientId] ?? 0) + c.quantity * batches;
      }
    }
  });

  int byName(CalcIngredient a, CalcIngredient b) => compareVietnamese(a.name, b.name);
  final totals = [
    for (final e in materials.entries) MaterialTotal(data.ingredients[e.key]!, e.value),
  ]..sort((a, b) => byName(a.ingredient, b.ingredient));

  return CalcResult(
    raw: totals.where((t) => t.ingredient.kind == IngredientKind.raw).toList(),
    packaging: totals.where((t) => t.ingredient.kind == IngredientKind.packaging).toList(),
    semis: [
      for (final e in semiNeeds.entries) SemiTotal(data.ingredients[e.key]!, e.value),
    ]..sort((a, b) => byName(a.ingredient, b.ingredient)),
    issues: issues.toList(),
  );
}

/// Bung [quantity] (theo đơn vị gốc) của 1 bán thành phẩm ra thành phần.
/// Dùng cho dòng phụ "= 500 g nếp + 200 ml nước cốt dừa + 5 g muối".
/// Trả về rỗng nếu chưa có công thức / thiếu "1 mẻ ra".
List<MaterialTotal> expandSemi(CalcData data, String semiId, double quantity) {
  final semi = data.ingredients[semiId];
  final batchYield = semi?.batchYield;
  if (semi == null || batchYield == null || batchYield <= 0) return const [];
  final batches = quantity / batchYield;
  return [
    for (final c in data.semiRecipes[semiId] ?? const <CalcComponent>[])
      if (data.ingredients[c.ingredientId] case final component?)
        if (component.kind != IngredientKind.semi) MaterialTotal(component, c.quantity * batches),
  ];
}
