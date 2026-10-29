// BỘ TÍNH ĐỢT BÁNH (hàm thuần, không phụ thuộc giao diện hay database).
//
// Quy tắc (CLAUDE.md 4.3, 4.5):
// - "Đơn hợp lệ" = đơn KHÔNG ở trạng thái Treo (on_hold) hoặc Hủy (cancelled).
//   Chỉ đơn hợp lệ được tính vào tổng bánh, tổng tiền, nguyên liệu dự kiến.
// - Gom đơn vào đợt: chỉ đơn Mới / Chờ giao.
// - Cờ "Đơn đặt thêm" (orders.is_late_addition) tính LÚC GÁN đơn vào đợt:
//   đợt Lên đơn → false; đợt Nấu bánh / Đang giao → true; bỏ khỏi đợt → false;
//   chuyển sang đợt khác → tính lại theo đợt mới. Đợt Hoàn thành → không cho gán.
// - Đổi trạng thái đợt: chỉ khi LÙI Nấu bánh → Lên đơn thì MỌI đơn của đợt thành đơn chính
//   (bấm "Bắt đầu nấu" lại: đơn đang có giữ là đơn chính, chỉ đơn gán sau đó mới là đặt thêm).
//   Các bước khác (đi tới, lùi Đang giao → Nấu bánh, Hoàn thành → Đang giao) giữ nguyên nhãn.
// - Tiền đơn tính bằng lib/core/calc/order_calc.dart.

import '../utils/vietnamese_text.dart';
import 'order_calc.dart';

/// Trạng thái đợt (batches.status), theo thứ tự đi tới.
enum BatchStatus {
  collecting('collecting', 'Lên đơn'),
  cooking('cooking', 'Nấu bánh'),
  delivering('delivering', 'Đang giao'),
  completed('completed', 'Hoàn thành');

  const BatchStatus(this.code, this.label);

  /// Giá trị lưu trong database.
  final String code;

  /// Tên hiển thị tiếng Việt.
  final String label;

  static BatchStatus fromCode(String? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => BatchStatus.collecting);

  /// Bước tiếp theo (null nếu đã Hoàn thành).
  BatchStatus? get next => index + 1 < values.length ? values[index + 1] : null;

  /// Bước trước (null nếu đang Lên đơn).
  BatchStatus? get previous => index > 0 ? values[index - 1] : null;

  /// Còn nhận đơn (gán đơn vào được) – mọi trạng thái trừ Hoàn thành.
  bool get acceptsOrders => this != completed;
}

/// Cờ "Đơn đặt thêm" khi gán đơn vào đợt đang ở [status].
/// Ném [StateError] nếu đợt đã Hoàn thành (không cho gán).
bool lateAdditionFor(BatchStatus status) => switch (status) {
  BatchStatus.collecting => false,
  BatchStatus.cooking || BatchStatus.delivering => true,
  BatchStatus.completed => throw StateError('Đợt đã Hoàn thành, không gán thêm đơn được.'),
};

/// Mã trạng thái đơn KHÔNG hợp lệ (Treo, Hủy).
const invalidOrderStatusCodes = {'on_hold', 'cancelled'};

/// Đơn hợp lệ = không Treo / Hủy.
bool isValidOrderStatus(String code) => !invalidOrderStatusCodes.contains(code);

/// Đơn gom vào đợt được: Mới / Chờ giao.
bool isAssignableOrderStatus(String code) => code == 'new' || code == 'awaiting_delivery';

/// Topping trên 1 dòng bánh (đầu vào bộ tính đợt).
class BatchToppingInput {
  const BatchToppingInput({
    required this.toppingId,
    required this.name,
    required this.unitPrice,
    required this.portionsPerItem,
  });

  final String toppingId;
  final String name;
  final int unitPrice;

  /// Số phần cho MỖI bánh.
  final int portionsPerItem;
}

/// Một dòng bánh của đơn (đầu vào bộ tính đợt).
class BatchLineInput {
  const BatchLineInput({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.toppings = const [],
  });

  final String productId;
  final String name;
  final int quantity;
  final int unitPrice;
  final List<BatchToppingInput> toppings;

  OrderLineCharge get charge => OrderLineCharge(
    quantity: quantity,
    unitPrice: unitPrice,
    toppings: [for (final t in toppings) ToppingCharge(t.unitPrice, t.portionsPerItem)],
  );
}

/// Một đơn trong đợt (đầu vào bộ tính đợt).
class BatchOrderInput {
  const BatchOrderInput({required this.statusCode, required this.isLateAddition, required this.lines});

  final String statusCode;
  final bool isLateAddition;
  final List<BatchLineInput> lines;
}

/// Tổng 1 loại bánh / 1 loại topping, tách Đơn chính / Đặt thêm.
class SplitCount {
  SplitCount(this.id, this.name);

  final String id;
  final String name;
  int main = 0;
  int late = 0;

  int get total => main + late;
}

/// Kết quả tổng hợp đợt (chỉ tính đơn hợp lệ).
class BatchSummary {
  const BatchSummary({
    required this.validOrders,
    required this.lateOrders,
    required this.invalidOrders,
    required this.products,
    required this.toppings,
    required this.mainRevenue,
    required this.lateRevenue,
  });

  /// Số đơn hợp lệ (gồm cả đơn đặt thêm).
  final int validOrders;

  /// Số đơn hợp lệ là Đơn đặt thêm.
  final int lateOrders;

  /// Số đơn Treo / Hủy (không tính vào tổng).
  final int invalidOrders;

  /// Bánh cần nấu theo loại (sắp xếp theo tổng giảm dần, rồi tên).
  final List<SplitCount> products;

  /// Tổng số PHẦN topping theo loại (= số phần mỗi bánh × số bánh).
  final List<SplitCount> toppings;

  final int mainRevenue;
  final int lateRevenue;

  int get revenue => mainRevenue + lateRevenue;

  int get totalItems => products.fold(0, (sum, p) => sum + p.total);
}

/// Tổng hợp các đơn của 1 đợt: số đơn, bánh theo loại, topping theo loại, tiền
/// – tách Đơn chính / Đặt thêm, bỏ qua đơn Treo / Hủy.
BatchSummary summarizeBatch(Iterable<BatchOrderInput> orders) {
  final products = <String, SplitCount>{};
  final toppings = <String, SplitCount>{};
  var valid = 0;
  var late = 0;
  var invalid = 0;
  var mainRevenue = 0;
  var lateRevenue = 0;

  for (final order in orders) {
    if (!isValidOrderStatus(order.statusCode)) {
      invalid++;
      continue;
    }
    valid++;
    if (order.isLateAddition) late++;
    for (final line in order.lines) {
      final p = products.putIfAbsent(line.productId, () => SplitCount(line.productId, line.name));
      for (final t in line.toppings) {
        final tc = toppings.putIfAbsent(t.toppingId, () => SplitCount(t.toppingId, t.name));
        final portions = t.portionsPerItem * line.quantity;
        if (order.isLateAddition) {
          tc.late += portions;
        } else {
          tc.main += portions;
        }
      }
      final amount = lineTotal(line.charge);
      if (order.isLateAddition) {
        p.late += line.quantity;
        lateRevenue += amount;
      } else {
        p.main += line.quantity;
        mainRevenue += amount;
      }
    }
  }

  int byTotal(SplitCount a, SplitCount b) {
    final c = b.total.compareTo(a.total);
    return c != 0 ? c : compareVietnamese(a.name, b.name);
  }

  return BatchSummary(
    validOrders: valid,
    lateOrders: late,
    invalidOrders: invalid,
    products: products.values.toList()..sort(byTotal),
    toppings: toppings.values.toList()..sort(byTotal),
    mainRevenue: mainRevenue,
    lateRevenue: lateRevenue,
  );
}

/// Đổi trạng thái đợt [from] → [to] có biến MỌI đơn của đợt thành đơn chính không.
/// Chỉ khi lùi Nấu bánh → Lên đơn.
bool clearsLateFlags(BatchStatus from, BatchStatus to) =>
    from == BatchStatus.cooking && to == BatchStatus.collecting;
