import '../../../core/utils/vn_date.dart';

/// Hình thức trả (payments.method).
enum PaymentMethod {
  cash('cash', 'Tiền mặt'),
  transfer('transfer', 'Chuyển khoản');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String? code) =>
      values.firstWhere((m) => m.code == code, orElse: () => PaymentMethod.cash);
}

/// Một lần trả tiền của đơn (payments).
class Payment {
  const Payment({
    required this.id,
    required this.orderId,
    required this.amount,
    required this.paidAt,
    required this.method,
    this.note,
    this.createdByName,
  });

  factory Payment.fromRow(Map<String, dynamic> r) => Payment(
    id: r['id'] as String,
    orderId: r['order_id'] as String? ?? '',
    amount: (r['amount'] as num?)?.toInt() ?? 0,
    paidAt: parseTimestamp(r['paid_at'] as String?) ?? DateTime.now().toUtc(),
    method: PaymentMethod.fromCode(r['method'] as String?),
    note: r['note'] as String?,
    createdByName: r['created_by_name'] as String?,
  );

  final String id;
  final String orderId;
  final int amount;

  /// Thời điểm trả (UTC); hiển thị theo giờ Việt Nam.
  final DateTime paidAt;
  final PaymentMethod method;
  final String? note;

  /// Người thu (lưu sẵn tên – migration 0009).
  final String? createdByName;

  /// "Thứ Ba, 03/11 – 10:30" (giờ Việt Nam).
  String get paidAtText => formatVnDateTime(paidAt);
}
