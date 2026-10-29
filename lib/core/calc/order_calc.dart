// BỘ TÍNH TIỀN ĐƠN HÀNG (hàm thuần, không phụ thuộc giao diện hay database).
// MỌI chỗ tính tiền đơn (form, danh sách, chi tiết, thanh toán, doanh thu) PHẢI dùng bộ này.
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.3):
// - Không giảm giá cả đơn, không phụ thu.
// - Tiền 1 dòng = số lượng × (giá 1 cái + Σ giá topping × số phần mỗi bánh).
// - Tổng đơn = Σ tiền các dòng.
// - Tiền là số nguyên VND → không có sai số làm tròn.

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
