import 'dart:math';

import '../../../core/utils/vn_date.dart';

/// Chữ dùng cho phần ngẫu nhiên của mã đơn (bỏ ký tự dễ nhầm 0/O, 1/I) – giống server.
const orderCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Mã đơn "DH-YYMMDD-XXX" theo ngày giờ Việt Nam, XXX ngẫu nhiên.
/// Tạo được khi offline; nếu 2 máy lỡ trùng, server tự đổi 3 ký tự cuối (migration 0001).
String generateOrderCode({DateTime? utcNow, Random? random}) {
  final now = vnNow(utcNow);
  final r = random ?? Random.secure();
  String two(int n) => n.toString().padLeft(2, '0');
  final date = '${two(now.year % 100)}${two(now.month)}${two(now.day)}';
  final suffix = List.generate(3, (_) => orderCodeAlphabet[r.nextInt(orderCodeAlphabet.length)]).join();
  return 'DH-$date-$suffix';
}
