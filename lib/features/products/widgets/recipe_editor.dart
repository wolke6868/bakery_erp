import 'package:flutter/widgets.dart';

import '../../../core/calc/recipe_calc.dart';
import '../models/product.dart';

/// Mô tả 1 loại công thức cho [RecipeSection]: đọc / ghi dòng ở bảng nào, được chọn
/// loại nguyên liệu nào, định lượng "cho 1 ..." gì, và Thử tính ra sao.
/// - Bánh: ProductRecipeEditor (định lượng cho 1 cái bánh).
/// - Bán thành phẩm: SemiRecipeEditor (định lượng cho 1 mẻ).
/// - Sau này topping: định lượng cho 1 phần.
abstract class RecipeEditor {
  String get storeId;

  /// Không cho chọn chính nó làm thành phần (bán thành phẩm). null nếu không cần.
  String? get selfIngredientId => null;

  /// Loại nguyên liệu được chọn vào công thức.
  Set<IngredientKind> get pickableKinds;

  /// "cho 1 cái bánh" / "cho 1 mẻ".
  String get perLabel;

  /// Câu giải thích ở đầu mục công thức.
  String get intro;

  /// Đơn vị số lượng của Thử tính: "bánh" / "mẻ".
  String get calcUnit;

  Stream<List<RecipeLine>> watchLines();
  Future<String?> findLine(String ingredientId);
  Future<void> addLine(String ingredientId, double quantity);
  Future<void> updateQuantity(String lineId, double quantity);
  Future<void> deleteLine(String lineId);

  /// Thử tính cho [count] bánh / mẻ.
  CalcResult calculate(CalcData data, int count);

  /// Câu xám khi công thức trống (ví dụ topping "chỉ cộng tiền").
  /// null = hiện nhãn cam "Chưa có công thức" (thiếu công thức là vấn đề).
  String? get emptyRecipeText => null;

  /// Nút "Sao chép công thức từ ..." (null = không có nút).
  String? get copyLabel => null;
  Future<void> copyFromOther(BuildContext context, List<RecipeLine> lines) async {}
}
