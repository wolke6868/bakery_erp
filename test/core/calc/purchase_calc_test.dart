// Test GIỮ LẠI: bộ tính đi chợ (bước 5.1) – chia dòng mua cho các đợt, còn cần mua, gợi ý số
// lượng (làm tròn lên), đơn giá thực tế.
import 'package:bakery_erp/core/calc/purchase_calc.dart';
import 'package:flutter_test/flutter_test.dart';

PurchaseLineInput line(String ingredient, double qty, int price, {double factor = 1000, String purchase = 'P1'}) =>
    PurchaseLineInput(purchaseId: purchase, ingredientId: ingredient, quantity: qty, factor: factor, totalPrice: price);

void main() {
  group('ví dụ bánh tét: 100 bánh cần 50 kg nếp', () {
    test('mua 60 kg giá 1.000.000 đ → đơn giá ≈ 16.667 đ/kg, còn cần mua = Đủ', () {
      const needBase = 50000.0; // 50 kg = 50.000 g
      final bought = line('nep', 60, 1000000);
      expect(unitPrice(bought.totalPrice, bought.quantity)!.round(), 16667);
      final alloc = allocatePurchases(
        [bought],
        {
          'P1': ['B1'],
        },
        (b, i) => needBase,
      );
      expect(alloc['B1']!['nep']!.baseQuantity, 60000);
      expect(alloc['B1']!['nep']!.amount, 1000000); // mua dư tính hết vào chi phí
      expect(remainingToBuy(needBase, alloc['B1']!['nep']!.baseQuantity), 0); // Đủ
    });

    test('chưa mua: gợi ý 50 kg; cần 50,2 kg → gợi ý 51 kg', () {
      expect(suggestPurchaseQuantity(50000, 1000), 50);
      expect(suggestPurchaseQuantity(50200, 1000), 51);
    });
  });

  test('gợi ý làm tròn LÊN theo đơn vị mua; không còn cần → 0; sai số số thực không làm tròn thừa', () {
    expect(suggestPurchaseQuantity(73, 10), 8); // 7,3 bó → 8 bó
    expect(suggestPurchaseQuantity(0, 1000), 0);
    expect(suggestPurchaseQuantity(-5, 1000), 0);
    expect(suggestPurchaseQuantity(0.1 * 3 * 1000, 100), 3); // 300,0000000004 g ÷ 100 → 3, không phải 4
    expect(suggestPurchaseQuantity(5, 0), 5); // hệ số hỏng → theo đơn vị gốc
  });

  test('đơn giá: tiền ÷ số lượng; số lượng 0 → không tính', () {
    expect(unitPrice(150000, 2.5), 60000);
    expect(unitPrice(1000, 0), isNull);
  });

  group('phiếu gắn nhiều đợt', () {
    test('chia lượng + tiền theo tỷ lệ lượng cần của từng đợt', () {
      // Đợt A cần 30 kg, đợt B cần 10 kg → mua 40 kg 800.000 đ chia 3 : 1.
      final shares = splitPurchaseLine(line('nep', 40, 800000), ['A', 'B'], (b) => b == 'A' ? 30000 : 10000);
      expect(shares['A']!.baseQuantity, 30000);
      expect(shares['B']!.baseQuantity, 10000);
      expect((shares['A']!.amount, shares['B']!.amount), (600000, 200000));
    });

    test('không đợt nào cần → chia đều; tổng tiền các phần đúng bằng tiền dòng', () {
      final shares = splitPurchaseLine(line('la', 10, 100000, factor: 50), ['A', 'B', 'C'], (_) => 0);
      expect(shares.values.map((s) => s.baseQuantity), everyElement(closeTo(500 / 3, 1e-9)));
      expect(shares.values.fold(0, (n, s) => n + s.amount), 100000);
      expect(shares.values.map((s) => s.amount).toList(), [33334, 33333, 33333]);
    });

    test('tiền lẻ: phần dư cho phần lẻ lớn nhất, tổng luôn khớp', () {
      final shares = splitPurchaseLine(line('x', 1, 100), ['A', 'B', 'C'], (b) => {'A': 1.0, 'B': 1.0, 'C': 1.0}[b]!);
      expect(shares.values.fold(0, (n, s) => n + s.amount), 100);
      final odd = splitPurchaseLine(line('x', 1, 10), ['A', 'B'], (b) => b == 'A' ? 2 : 1); // 6,67 / 3,33
      expect((odd['A']!.amount, odd['B']!.amount), (7, 3));
    });

    test('phiếu không gắn đợt nào → không chia', () {
      expect(splitPurchaseLine(line('x', 1, 10), const [], (_) => 1), isEmpty);
    });
  });

  test('còn cần mua của 1 nhóm đợt = cần − đã mua đã chia (mọi phiếu); cộng dồn nhiều phiếu', () {
    // Đợt A cần 30 kg nếp, đợt B cần 10 kg.
    double need(String b, String i) => i == 'nep' ? (b == 'A' ? 30000 : 10000) : 0;
    final lines = [
      line('nep', 20, 400000, purchase: 'P1'), // phiếu chung A + B → A 15 kg, B 5 kg
      line('nep', 10, 210000, purchase: 'P2'), // phiếu chỉ A → A 10 kg
    ];
    final alloc = allocatePurchases(lines, {
      'P1': ['A', 'B'],
      'P2': ['A'],
    }, need);
    expect(alloc['A']!['nep']!.baseQuantity, 25000);
    expect(alloc['B']!['nep']!.baseQuantity, 5000);
    expect(alloc['A']!['nep']!.amount, 300000 + 210000);
    expect(remainingToBuy(30000, alloc['A']!['nep']!.baseQuantity), 5000); // A còn 5 kg
    // Nhóm A + B: cần 40 kg, đã chia 30 kg → còn 10 kg.
    final groupBought = alloc['A']!['nep']!.baseQuantity + alloc['B']!['nep']!.baseQuantity;
    expect(remainingToBuy(40000, groupBought), 10000);
    expect(suggestPurchaseQuantity(remainingToBuy(40000, groupBought), 1000), 10);
  });
}
