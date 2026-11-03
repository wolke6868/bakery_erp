// MÀU DÒNG ĐƠN THEO TRẠNG THÁI THANH TOÁN (bước 3.6c) – dùng trong CHI TIẾT ĐỢT (tab Đơn hàng
// giữ màu theo đợt). Pastel nhạt; chữ của theme trên mọi nền đủ tương phản (≥ 4.5 : 1, test
// test/core/theme/payment_palette_test.dart).
//   Chưa trả = xám nhạt · Đã cọc = vàng nhạt · Đã trả đủ = xanh lá nhạt · Trả dư = đỏ nhạt.
// Trạng thái ĐƠN chỉ hiện bằng nhãn nhỏ; đơn Hủy chữ mờ + gạch ngang; đơn đặt thêm vạch cam.

import 'package:flutter/material.dart';

import '../calc/order_calc.dart';

/// Nền cả dòng theo trạng thái thanh toán.
Color paymentRowColor(PaymentStatus status) => switch (status) {
  PaymentStatus.unpaid => Colors.grey.shade100,
  PaymentStatus.deposit => Colors.amber.shade50,
  PaymentStatus.paid => Colors.green.shade50,
  PaymentStatus.overpaid => Colors.red.shade50,
};

/// Màu chữ nhấn (số tiền / dấu ✓) theo trạng thái thanh toán – chữ đậm, cùng tông nền.
Color paymentInkColor(PaymentStatus status) => switch (status) {
  PaymentStatus.unpaid => Colors.grey.shade900,
  PaymentStatus.deposit => Colors.brown.shade900,
  PaymentStatus.paid => Colors.green.shade900,
  PaymentStatus.overpaid => Colors.red.shade900,
};
