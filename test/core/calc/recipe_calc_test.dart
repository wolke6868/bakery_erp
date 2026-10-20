// Unit test cho bộ tính công thức (lib/core/calc). GIỮ LẠI: đây là lõi tính toán
// cho Thử tính, Đi chợ và Lời/lỗ. Chạy: flutter test
import 'package:bakery_erp/core/calc/calc_format.dart';
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dữ liệu ví dụ bánh tét (CLAUDE.md 4.2).
CalcData banhTetData({bool withSemiRecipe = true}) {
  const nep = CalcIngredient(
    id: 'nep', name: 'Nếp', kind: IngredientKind.raw,
    baseUnit: 'g', purchaseUnit: 'kg', purchaseFactor: 1000);
  const nuocCotDua = CalcIngredient(
    id: 'ncd', name: 'Nước cốt dừa', kind: IngredientKind.raw,
    baseUnit: 'ml', purchaseUnit: 'lít', purchaseFactor: 1000);
  const muoi = CalcIngredient(
    id: 'muoi', name: 'Muối', kind: IngredientKind.raw,
    baseUnit: 'g', purchaseUnit: 'kg', purchaseFactor: 1000);
  const nepXao = CalcIngredient(
    id: 'nep_xao', name: 'Nếp xào', kind: IngredientKind.semi,
    baseUnit: 'g', batchYield: 5000);
  const laChuoi = CalcIngredient(
    id: 'la', name: 'Lá chuối', kind: IngredientKind.packaging,
    baseUnit: 'lá', purchaseUnit: 'bó', purchaseFactor: 50);
  const day = CalcIngredient(
    id: 'day', name: 'Dây buộc', kind: IngredientKind.packaging,
    baseUnit: 'sợi', purchaseUnit: 'cuộn', purchaseFactor: 100);

  return CalcData(
    ingredients: {
      for (final i in [nep, nuocCotDua, muoi, nepXao, laChuoi, day]) i.id: i,
    },
    productRecipes: {
      'banh_tet': const [
        CalcComponent('nep_xao', 500),
        CalcComponent('la', 4),
        CalcComponent('day', 2),
      ],
    },
    semiRecipes: {
      if (withSemiRecipe)
        'nep_xao': const [
          CalcComponent('nep', 5000),
          CalcComponent('ncd', 2000),
          CalcComponent('muoi', 50),
        ],
    },
  );
}

Map<String, String> show(List<MaterialTotal> totals) =>
    {for (final t in totals) t.ingredient.name: formatMaterialTotal(t)};

void main() {
  group('ví dụ bánh tét – 100 bánh tét nhân đậu', () {
    final result = calculateRequirements(banhTetData(), products: {'banh_tet': 100});

    test('nguyên liệu thô (đã bung nếp xào)', () {
      expect(show(result.raw), {
        'Muối': '500 g ≈ 0,5 kg',
        'Nếp': '50.000 g ≈ 50 kg',
        'Nước cốt dừa': '20.000 ml ≈ 20 lít',
      });
      // Sắp xếp theo tên tiếng Việt.
      expect(result.raw.map((t) => t.ingredient.name), ['Muối', 'Nếp', 'Nước cốt dừa']);
    });

    test('vật tư tách nhóm riêng', () {
      expect(show(result.packaging), {
        'Dây buộc': '200 sợi ≈ 2 cuộn',
        'Lá chuối': '400 lá ≈ 8 bó',
      });
    });

    test('bán thành phẩm cần làm kèm số mẻ', () {
      expect(result.semis, hasLength(1));
      expect(result.semis.single.ingredient.name, 'Nếp xào');
      expect(result.semis.single.quantity, 50000);
      expect(result.semis.single.batches, 10);
      expect(formatSemiTotal(result.semis.single), '50.000 g ≈ 10 mẻ');
      expect(result.issues, isEmpty);
    });
  });

  test('dòng phụ bung bán thành phẩm cho 1 bánh', () {
    final parts = expandSemi(banhTetData(), 'nep_xao', 500);
    expect(formatExpansion(parts), '= 500 g Nếp + 200 ml Nước cốt dừa + 5 g Muối');
  });

  test('tính trực tiếp theo số mẻ bán thành phẩm (Thử tính của bán thành phẩm)', () {
    // 3 mẻ nếp xào = 3 × 5000 g.
    final result = calculateRequirements(banhTetData(), semis: {'nep_xao': 3 * 5000});
    expect(show(result.raw)['Nếp'], '15.000 g ≈ 15 kg');
    expect(result.packaging, isEmpty);
    expect(formatSemiTotal(result.semis.single), '15.000 g ≈ 3 mẻ');
  });

  test('bán thành phẩm chưa có công thức → báo thiếu, không lặng lẽ bỏ qua', () {
    final result = calculateRequirements(banhTetData(withSemiRecipe: false), products: {'banh_tet': 100});
    expect(result.issues, [const CalcIssue(CalcIssueKind.semiWithoutRecipe, 'Nếp xào')]);
    expect(result.issues.single.message, contains('chưa có công thức mẻ'));
    // Vẫn tính được phần không phụ thuộc bán thành phẩm, và vẫn liệt kê bán thành phẩm cần làm.
    expect(show(result.packaging)['Lá chuối'], '400 lá ≈ 8 bó');
    expect(formatSemiTotal(result.semis.single), '50.000 g ≈ 10 mẻ');
    expect(result.raw, isEmpty);
  });

  test('bán thành phẩm thiếu "1 mẻ ra" → báo thiếu', () {
    final base = banhTetData();
    final data = CalcData(
      ingredients: {
        ...base.ingredients,
        'nep_xao': const CalcIngredient(
          id: 'nep_xao', name: 'Nếp xào', kind: IngredientKind.semi, baseUnit: 'g'),
      },
      productRecipes: base.productRecipes,
      semiRecipes: base.semiRecipes,
    );
    final result = calculateRequirements(data, products: {'banh_tet': 10});
    expect(result.issues, [const CalcIssue(CalcIssueKind.semiWithoutYield, 'Nếp xào')]);
    expect(result.semis.single.batches, isNull);
    expect(formatSemiTotal(result.semis.single), '5.000 g');
  });

  test('nguyên liệu không tồn tại và lồng bán thành phẩm → báo, không làm hỏng phần còn lại', () {
    final base = banhTetData();
    final data = CalcData(
      ingredients: {
        ...base.ingredients,
        'nhan': const CalcIngredient(
          id: 'nhan', name: 'Nhân đậu', kind: IngredientKind.semi, baseUnit: 'g', batchYield: 1000),
      },
      productRecipes: {
        'banh_tet': [...base.productRecipes['banh_tet']!, const CalcComponent('da_xoa', 3)],
      },
      semiRecipes: {
        'nep_xao': [...base.semiRecipes['nep_xao']!, const CalcComponent('nhan', 10)],
      },
    );
    final result = calculateRequirements(data, products: {'banh_tet': 100});
    expect(result.issues.map((i) => i.kind).toSet(), {
      CalcIssueKind.unknownIngredient,
      CalcIssueKind.nestedSemi,
    });
    expect(show(result.raw)['Nếp'], '50.000 g ≈ 50 kg');
  });

  test('không làm tròn khi tính, chỉ làm tròn khi hiển thị', () {
    const sugar = CalcIngredient(
      id: 'duong', name: 'Đường', kind: IngredientKind.raw,
      baseUnit: 'g', purchaseUnit: 'kg', purchaseFactor: 1000);
    final data = CalcData(
      ingredients: {'duong': sugar},
      productRecipes: {
        'a': const [CalcComponent('duong', 0.0004)],
        'b': const [CalcComponent('duong', 0.0004)],
      },
    );
    // Mỗi bánh 0,0004 g (hiển thị riêng sẽ thành 0), cộng 2 loại × 5 bánh = 0,004 g.
    final result = calculateRequirements(data, products: {'a': 5, 'b': 5});
    expect(result.raw.single.quantity, closeTo(0.004, 1e-12));
    expect(formatMaterialTotal(result.raw.single), '0,004 g ≈ 0 kg');
  });

  test('cộng dồn nhiều bánh dùng chung nguyên liệu, bỏ qua số lượng ≤ 0', () {
    final base = banhTetData();
    final data = CalcData(
      ingredients: base.ingredients,
      productRecipes: {
        ...base.productRecipes,
        'banh_tet_nho': const [CalcComponent('nep_xao', 250), CalcComponent('la', 2)],
      },
      semiRecipes: base.semiRecipes,
    );
    final result = calculateRequirements(data, products: {'banh_tet': 10, 'banh_tet_nho': 20, 'x': 0});
    // 10 × 500 + 20 × 250 = 10.000 g nếp xào = 2 mẻ.
    expect(formatSemiTotal(result.semis.single), '10.000 g ≈ 2 mẻ');
    expect(show(result.packaging)['Lá chuối'], '80 lá ≈ 1,6 bó');
  });

  test('hệ số 1 / cùng đơn vị thì không hiện phần ≈', () {
    const egg = CalcIngredient(
      id: 'trung', name: 'Trứng', kind: IngredientKind.raw,
      baseUnit: 'quả', purchaseUnit: 'quả', purchaseFactor: 1);
    final data = CalcData(
      ingredients: {'trung': egg},
      productRecipes: {'p': const [CalcComponent('trung', 2)]},
    );
    final result = calculateRequirements(data, products: {'p': 10});
    expect(formatMaterialTotal(result.raw.single), '20 quả');
  });

  test('IngredientKind đọc từ database', () {
    expect(IngredientKind.fromCode('semi'), IngredientKind.semi);
    expect(IngredientKind.fromCode('packaging').label, 'Vật tư');
    expect(IngredientKind.fromCode(null), IngredientKind.raw);
  });

  group('topping', () {
    /// Bánh tét + topping "Thêm trứng muối" (1 phần = 1 quả), "Thêm nếp xào"
    /// (1 phần = 100 g nếp xào – bán thành phẩm) và "Gói giấy kiếng" (chỉ cộng tiền).
    CalcData withToppings() {
      final base = banhTetData();
      const trungMuoi = CalcIngredient(
        id: 'trung_muoi', name: 'Trứng muối', kind: IngredientKind.raw,
        baseUnit: 'quả', purchaseUnit: 'quả', purchaseFactor: 1);
      return CalcData(
        ingredients: {...base.ingredients, trungMuoi.id: trungMuoi},
        productRecipes: base.productRecipes,
        semiRecipes: base.semiRecipes,
        toppingRecipes: {
          'them_trung_muoi': const [CalcComponent('trung_muoi', 1)],
          'them_nep_xao': const [CalcComponent('nep_xao', 100)],
        },
      );
    }

    test('100 bánh tét, 20 bánh có 2 phần "Thêm trứng muối" → thêm 40 quả trứng muối', () {
      final result = calculateRequirements(withToppings(), lines: const [
        CalcLine('banh_tet', 80),
        CalcLine('banh_tet', 20, toppings: [CalcToppingPortion('them_trung_muoi', 2)]),
      ]);
      expect(show(result.raw), {
        'Muối': '500 g ≈ 0,5 kg',
        'Nếp': '50.000 g ≈ 50 kg',
        'Nước cốt dừa': '20.000 ml ≈ 20 lít',
        'Trứng muối': '40 quả',
      });
      expect(show(result.packaging), {
        'Dây buộc': '200 sợi ≈ 2 cuộn',
        'Lá chuối': '400 lá ≈ 8 bó',
      });
      expect(formatSemiTotal(result.semis.single), '50.000 g ≈ 10 mẻ');
      expect(result.issues, isEmpty);
    });

    test('topping dùng bán thành phẩm cũng được bung ra nguyên liệu thô', () {
      // 10 bánh, mỗi bánh 3 phần "Thêm nếp xào" (100 g/phần) = 3.000 g nếp xào thêm.
      final result = calculateRequirements(withToppings(), lines: const [
        CalcLine('banh_tet', 10, toppings: [CalcToppingPortion('them_nep_xao', 3)]),
      ]);
      // Nếp xào: 10 × 500 + 10 × 3 × 100 = 8.000 g = 1,6 mẻ → nếp 8.000 g.
      expect(formatSemiTotal(result.semis.single), '8.000 g ≈ 1,6 mẻ');
      expect(show(result.raw)['Nếp'], '8.000 g ≈ 8 kg');
    });

    test('topping không có công thức = chỉ cộng tiền: không thêm nguyên liệu, không báo lỗi', () {
      final result = calculateRequirements(withToppings(), lines: const [
        CalcLine('banh_tet', 10, toppings: [CalcToppingPortion('goi_giay_kieng', 1)]),
      ]);
      final plain = calculateRequirements(withToppings(), products: {'banh_tet': 10});
      expect(show(result.raw), show(plain.raw));
      expect(result.issues, isEmpty);
    });

    test('thử tính riêng topping theo số phần', () {
      final result = calculateRequirements(withToppings(), toppings: {'them_trung_muoi': 15});
      expect(show(result.raw), {'Trứng muối': '15 quả'});
    });

    test('dòng có số bánh = 0 thì bỏ qua cả topping', () {
      final result = calculateRequirements(withToppings(), lines: const [
        CalcLine('banh_tet', 0, toppings: [CalcToppingPortion('them_trung_muoi', 2)]),
      ]);
      expect(result.isEmpty, isTrue);
    });
  });
}
