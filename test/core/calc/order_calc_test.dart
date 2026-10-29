// Unit test GIỮ LẠI cho bộ tính tiền đơn (lib/core/calc/order_calc.dart).
import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/core/utils/vn_number.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dòng không topping', () {
    const line = OrderLineCharge(quantity: 3, unitPrice: 150000);
    expect(lineTotal(line), 450000);
  });

  test('topping nhiều phần: 2 bánh × (150.000 + 10.000 × 2 phần + 5.000 × 1 phần)', () {
    const line = OrderLineCharge(
      quantity: 2,
      unitPrice: 150000,
      toppings: [ToppingCharge(10000, 2), ToppingCharge(5000, 1)],
    );
    expect(toppingAmountPerItem(line), 25000);
    expect(itemPriceWithToppings(line), 175000);
    expect(lineTotal(line), 350000);
  });

  test('giá riêng thay cho bảng giá', () {
    const custom = OrderLineCharge(quantity: 1, unitPrice: 199000, toppings: [ToppingCharge(10000, 1)]);
    expect(lineTotal(custom), 209000);
  });

  test('topping giá 0 (chỉ ghi chú) không đổi tiền', () {
    const line = OrderLineCharge(quantity: 4, unitPrice: 80000, toppings: [ToppingCharge(0, 3)]);
    expect(lineTotal(line), 320000);
  });

  test('tổng đơn nhiều dòng', () {
    final lines = [
      const OrderLineCharge(quantity: 100, unitPrice: 85000),
      const OrderLineCharge(quantity: 20, unitPrice: 85000, toppings: [ToppingCharge(10000, 2)]),
      const OrderLineCharge(quantity: 1, unitPrice: 1250000),
    ];
    // 8.500.000 + 20 × 105.000 (= 2.100.000) + 1.250.000
    expect(orderTotal(lines), 11850000);
    expect(formatVnd(orderTotal(lines)), '11.850.000 đ');
    expect(orderTotal(const []), 0);
  });

  test('số lượng lớn: tiền là số nguyên, không sai số', () {
    const line = OrderLineCharge(
      quantity: 9999,
      unitPrice: 333333,
      toppings: [ToppingCharge(11111, 3), ToppingCharge(7777, 2)],
    );
    // 333.333 + 33.333 + 15.554 = 382.220 / cái → × 9.999
    expect(lineTotal(line), 382220 * 9999);
    expect(lineTotal(line), 3821817780);
    expect(lineTotal(line), isA<int>());
  });
}
