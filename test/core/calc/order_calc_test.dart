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

  group('thanh toán', () {
    test('tổng đã trả / còn lại, nhiều lần trả', () {
      final paid = totalPaid(const [300000, 200000, 150000]);
      expect(paid, 650000);
      expect(amountRemaining(1000000, paid), 350000);
      expect(totalPaid(const []), 0);
    });

    test('4 trạng thái', () {
      expect(paymentStatusOf(1000000, 0), PaymentStatus.unpaid);
      expect(paymentStatusOf(1000000, 300000), PaymentStatus.deposit);
      expect(paymentStatusOf(1000000, 999999), PaymentStatus.deposit);
      expect(paymentStatusOf(1000000, 1000000), PaymentStatus.paid);
      expect(paymentStatusOf(1000000, 1200000), PaymentStatus.overpaid);
      expect(amountRemaining(1000000, 1200000), -200000);
    });

    test('đơn 0 đ: chưa trả gì = Đã trả đủ; trả bất kỳ = Trả dư', () {
      expect(paymentStatusOf(0, 0), PaymentStatus.paid);
      expect(paymentStatusOf(0, 1000), PaymentStatus.overpaid);
      expect(depositAmount(0, 30), 0);
      expect(maxPayment(total: 0, paid: 0), 0);
    });

    test('cọc theo % làm tròn LÊN tới 1.000 đ, không vượt tổng', () {
      expect(depositAmount(1250000, 30), 375000);
      expect(depositAmount(1234567, 30), 371000); // 370.370,1 → 371.000
      expect(depositAmount(1234567, 50), 618000); // 617.283,5 → 618.000
      expect(depositAmount(1000, 30), 1000); // 300 → 1.000
      expect(depositAmount(500, 50), 500); // 250 → 1.000 nhưng không vượt tổng 500
    });

    test('giới hạn 1 lần trả: số còn lại (+ số đang sửa)', () {
      expect(maxPayment(total: 1000000, paid: 300000), 700000);
      expect(maxPayment(total: 1000000, paid: 300000, editingAmount: 300000), 1000000);
      expect(maxPayment(total: 1000000, paid: 1200000), 0); // đã trả dư
      expect(validatePaymentAmount(700000, 700000), isNull);
      expect(validatePaymentAmount(700001, 700000), contains('700.000 đ'));
      expect(validatePaymentAmount(0, 700000), isNotNull);
      expect(validatePaymentAmount(null, 700000), isNotNull);
      expect(validatePaymentAmount(-5, 700000), isNotNull);
    });
  });
}
