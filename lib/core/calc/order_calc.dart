// BỘ TÍNH TIỀN ĐƠN HÀNG (hàm thuần, không phụ thuộc giao diện hay database).
// MỌI chỗ tính tiền đơn (form, danh sách, chi tiết, thanh toán, doanh thu) PHẢI dùng bộ này.
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.3):
// - Không giảm giá cả đơn, không phụ thu.
// - Tiền 1 dòng = số lượng × (giá 1 cái + Σ giá topping × số phần mỗi bánh).
// - Tổng đơn = Σ tiền các dòng.
// - Tiền là số nguyên VND → không có sai số làm tròn.

import '../utils/vn_number.dart';

/// Topping trên 1 dòng: [unitPrice] cho 1 phần, [portionsPerItem] phần cho MỖI bánh.
class ToppingCharge {
  const ToppingCharge(this.unitPrice, this.portionsPerItem);
  final int unitPrice;
  final int portionsPerItem;
}

/// Một dòng bánh để tính tiền.
class OrderLineCharge {
  const OrderLineCharge({required this.quantity, required this.unitPrice, this.toppings = const []});
  final int quantity;

  /// Giá 1 cái (theo bảng giá, hoặc giá riêng).
  final int unitPrice;
  final List<ToppingCharge> toppings;
}

/// Tiền topping cho 1 cái bánh = Σ giá topping × số phần.
int toppingAmountPerItem(OrderLineCharge line) =>
    line.toppings.fold(0, (sum, t) => sum + t.unitPrice * t.portionsPerItem);

/// Giá 1 cái kể cả topping.
int itemPriceWithToppings(OrderLineCharge line) => line.unitPrice + toppingAmountPerItem(line);

/// Tiền 1 dòng = số lượng × (giá 1 cái + topping mỗi cái).
int lineTotal(OrderLineCharge line) => line.quantity * itemPriceWithToppings(line);

/// Tổng đơn = Σ tiền các dòng.
int orderTotal(Iterable<OrderLineCharge> lines) => lines.fold(0, (sum, l) => sum + lineTotal(l));

// ---------------------------------------------------------------------------
// THANH TOÁN (bước 3.5). QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.4):
// - Trạng thái tự tính từ tổng đã trả so với tổng đơn: Chưa trả (0) / Đã cọc (0 < đã trả
//   < tổng) / Đã trả đủ (= tổng) / Trả dư (> tổng – cảnh báo, không chặn).
// - Không cho ghi tiền vượt số còn lại; không ghi tiền vào đơn Đã hủy. Hoàn tiền ngoài app.
// ---------------------------------------------------------------------------

/// Trạng thái thanh toán (tự tính, không lưu).
enum PaymentStatus {
  unpaid('Chưa trả'),
  deposit('Đã cọc'),
  paid('Đã trả đủ'),
  overpaid('Trả dư');

  const PaymentStatus(this.label);
  final String label;
}

/// Tổng đã trả = Σ các lần trả.
int totalPaid(Iterable<int> amounts) => amounts.fold(0, (sum, a) => sum + a);

/// Còn lại = tổng đơn − đã trả (âm nếu trả dư).
int amountRemaining(int total, int paid) => total - paid;

/// Trạng thái thanh toán. Đơn 0 đ chưa trả gì = Đã trả đủ (không còn gì phải thu).
PaymentStatus paymentStatusOf(int total, int paid) {
  if (paid > total) return PaymentStatus.overpaid;
  if (paid == total) return PaymentStatus.paid;
  if (paid == 0) return PaymentStatus.unpaid;
  return PaymentStatus.deposit;
}

/// Tiền cọc theo [percent]% tổng đơn, LÀM TRÒN LÊN tới 1.000 đ (không vượt tổng đơn).
int depositAmount(int total, int percent) {
  if (total <= 0 || percent <= 0) return 0;
  final raw = total * percent;
  final rounded = ((raw + 100 * 1000 - 1) ~/ (100 * 1000)) * 1000;
  return rounded > total ? total : rounded;
}

/// Số tiền tối đa được ghi cho 1 lần trả = số còn lại (+ chính số tiền đang sửa, nếu sửa).
/// Không âm.
int maxPayment({required int total, required int paid, int editingAmount = 0}) {
  final max = total - paid + editingAmount;
  return max < 0 ? 0 : max;
}

/// Kiểm tra số tiền 1 lần trả: > 0 và ≤ [max]. Trả về câu báo lỗi hoặc null.
String? validatePaymentAmount(int? amount, int max) {
  if (amount == null || amount <= 0) return 'Nhập số tiền lớn hơn 0';
  if (amount > max) return 'Vượt số còn lại – chỉ được ghi tối đa ${formatVnd(max)}';
  return null;
}

