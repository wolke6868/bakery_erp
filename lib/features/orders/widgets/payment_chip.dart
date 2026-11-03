import 'package:flutter/material.dart';

import '../../../core/calc/order_calc.dart';
import '../models/payment.dart';

/// Màu nhãn thanh toán: đỏ nhạt Chưa trả / vàng nhạt Đã cọc / xanh lá nhạt Đã trả đủ / ĐỎ Trả dư.
(Color background, Color foreground) paymentStatusColors(PaymentStatus status) => switch (status) {
  PaymentStatus.unpaid => (Colors.red.shade50, Colors.red.shade800),
  PaymentStatus.deposit => (Colors.amber.shade100, Colors.brown.shade900),
  PaymentStatus.paid => (Colors.green.shade50, Colors.green.shade800),
  PaymentStatus.overpaid => (Colors.red.shade700, Colors.white),
};

/// Nhãn trạng thái thanh toán có màu.
class PaymentChip extends StatelessWidget {
  const PaymentChip(this.status, {super.key});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = paymentStatusColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.payments_outlined, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(status.label, style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Biểu tượng riêng cho từng hình thức trả: tờ tiền (Tiền mặt) / ngân hàng (Chuyển khoản).
IconData paymentMethodIcon(PaymentMethod method) => switch (method) {
  PaymentMethod.cash => Icons.payments,
  PaymentMethod.transfer => Icons.account_balance,
};

/// Màu biểu tượng hình thức trả: xanh lá (Tiền mặt) / xanh dương (Chuyển khoản).
Color paymentMethodColor(PaymentMethod method) => switch (method) {
  PaymentMethod.cash => Colors.green.shade700,
  PaymentMethod.transfer => Colors.blue.shade700,
};
