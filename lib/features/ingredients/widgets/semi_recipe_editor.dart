import '../../../core/calc/recipe_calc.dart';
import '../../products/models/product.dart';
import '../../products/widgets/recipe_editor.dart';
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';

/// Công thức 1 MẺ của bán thành phẩm. Chỉ 1 cấp: thành phần chỉ là Nguyên liệu
/// hoặc Vật tư, không phải bán thành phẩm, không phải chính nó.
class SemiRecipeEditor extends RecipeEditor {
  SemiRecipeEditor({required this.storeId, required this.semi});

  @override
  final String storeId;
  final Ingredient semi;

  static const _repo = IngredientRepository();

  @override
  String? get selfIngredientId => semi.id;

  @override
  Set<IngredientKind> get pickableKinds => {IngredientKind.raw, IngredientKind.packaging};

  @override
  String get perLabel => 'cho 1 mẻ';

  @override
  String get intro => 'Định lượng nguyên liệu / vật tư cho 1 mẻ (theo đơn vị gốc của từng thứ). '
      '${semi.batchYieldText}.';

  @override
  String get calcUnit => 'mẻ';

  @override
  Stream<List<RecipeLine>> watchLines() => _repo.watchSemiRecipe(semi.id);

  @override
  Future<String?> findLine(String ingredientId) => _repo.findSemiLine(semi.id, ingredientId);

  @override
  Future<void> addLine(String ingredientId, double quantity) => _repo.addSemiLine(
        storeId: storeId,
        semiId: semi.id,
        componentId: ingredientId,
        quantity: quantity,
      );

  @override
  Future<void> updateQuantity(String lineId, double quantity) =>
      _repo.updateSemiQuantity(lineId, quantity);

  @override
  Future<void> deleteLine(String lineId) => _repo.deleteSemiLine(lineId);

  /// Thử tính theo số MẺ: lượng cần = số mẻ × "1 mẻ ra".
  @override
  CalcResult calculate(CalcData data, int count) {
    final batchYield = data.ingredients[semi.id]?.batchYield;
    if (batchYield == null || batchYield <= 0) {
      return CalcResult(
        raw: const [],
        packaging: const [],
        semis: const [],
        issues: [CalcIssue(CalcIssueKind.semiWithoutYield, semi.name)],
      );
    }
    return calculateRequirements(data, semis: {semi.id: count * batchYield});
  }
}
