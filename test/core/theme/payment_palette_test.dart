// Test GIỮ LẠI: màu dòng đơn theo trạng thái thanh toán (chi tiết đợt) – đủ tương phản, đúng quy ước.
import 'package:bakery_erp/core/calc/order_calc.dart';
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/core/theme/payment_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('4 trạng thái thanh toán → 4 màu nền khác nhau, đúng tông', () {
    expect(paymentRowColor(PaymentStatus.unpaid), Colors.grey.shade100);
    expect(paymentRowColor(PaymentStatus.deposit), Colors.amber.shade50);
    expect(paymentRowColor(PaymentStatus.paid), Colors.green.shade50);
    expect(paymentRowColor(PaymentStatus.overpaid), Colors.red.shade50);
    expect(PaymentStatus.values.map(paymentRowColor).toSet(), hasLength(4));
  });

  test('chữ đọc rõ trên mọi nền (≥ 4.5 : 1): chữ thường, chữ mờ, chữ nhấn', () {
    final colors = AppTheme.light.colorScheme; // màu chữ THẬT của theme app
    for (final s in PaymentStatus.values) {
      final bg = paymentRowColor(s);
      expect(contrast(colors.onSurface, bg), greaterThanOrEqualTo(4.5), reason: '${s.name} – chữ');
      expect(contrast(colors.onSurfaceVariant, bg), greaterThanOrEqualTo(4.5), reason: '${s.name} – chữ mờ');
      expect(contrast(paymentInkColor(s), bg), greaterThanOrEqualTo(4.5), reason: '${s.name} – số tiền');
    }
  });
}
