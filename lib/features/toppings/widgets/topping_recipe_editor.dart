import '../../../core/calc/recipe_calc.dart';
import '../../products/models/product.dart';
import '../../products/widgets/recipe_editor.dart';
import '../data/topping_repository.dart';
import '../models/topping.dart';

/// Công thức TOPPING: định lượng cho 1 PHẦN; chọn được cả 3 loại nguyên liệu.
/// Không có công thức = topping chỉ cộng tiền (không phải lỗi).
class ToppingRecipeEditor extends RecipeEditor {
  ToppingRecipeEditor({required this.storeId, required this.topping});

  @override
  final String storeId;
  final Topping topping;

  static const _repo = ToppingRepository();

  @override
  Set<IngredientKind> get pickableKinds => IngredientKind.values.toSet();

  @override
  String get perLabel => 'cho 1 phần';

  @override
  String get intro => 'Định lượng cho 1 phần topping (theo đơn vị gốc). Khi tính, app nhân '
      'theo số phần mỗi bánh × số bánh, và tự bung bán thành phẩm ra nguyên liệu.';

  @override
  String get calcUnit => 'phần';

  @override
  String get emptyRecipeText => 'Topping này chỉ cộng tiền, không tốn nguyên liệu.';

  @override
  Stream<List<RecipeLine>> watchLines() => _repo.watchRecipe(topping.id);

  @override
  Future<String?> findLine(String ingredientId) => _repo.findRecipeLine(topping.id, ingredientId);

  @override
  Future<void> addLine(String ingredientId, double quantity) => _repo.addRecipeLine(
        storeId: storeId,
        toppingId: topping.id,
        ingredientId: ingredientId,
        quantity: quantity,
      );

  @override
  Future<void> updateQuantity(String lineId, double quantity) =>
      _repo.updateRecipeQuantity(lineId, quantity);

  @override
  Future<void> deleteLine(String lineId) => _repo.deleteRecipeLine(lineId);

  @override
  CalcResult calculate(CalcData data, int count) =>
      calculateRequirements(data, toppings: {topping.id: count});
}
