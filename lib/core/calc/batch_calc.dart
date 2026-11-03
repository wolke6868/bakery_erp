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
bool clearsLateFlags(BatchStatus from, BatchStatus to) => from == BatchStatus.cooking && to == BatchStatus.collecting;

// ---------------------------------------------------------------------------
// TRẠNG THÁI ĐƠN ĐI THEO TRẠNG THÁI ĐỢT (bước 3.6b). Chỉ đụng tới đơn Mới / Chờ giao;
// đơn Treo / Hủy / Đã giao luôn giữ nguyên. Cờ "Đơn đặt thêm" theo quy tắc riêng ở trên.
// ---------------------------------------------------------------------------

const _orderNew = 'new';
const _orderAwaiting = 'awaiting_delivery';

/// Đợt Nấu bánh → "Bắt đầu giao": mọi đơn Mới của đợt chuyển Chờ giao.
bool promotesNewOrders(BatchStatus from, BatchStatus to) => from == BatchStatus.cooking && to == BatchStatus.delivering;

/// Lùi đợt Đang giao → Nấu bánh: hỏi thêm "Chuyển X đơn Chờ giao về Mới?" (mặc định có).
bool offersDemoteAwaiting(BatchStatus from, BatchStatus to) =>
    from == BatchStatus.delivering && to == BatchStatus.cooking;

/// Trạng thái đơn khi GÁN vào đợt đang ở [batchStatus] (tạo mới trong đợt / gom / chọn đợt
/// trong form): đợt Đang giao + đơn Mới → Chờ giao; còn lại giữ nguyên.
String statusWhenAssigned(String orderStatus, BatchStatus batchStatus) =>
    batchStatus == BatchStatus.delivering && orderStatus == _orderNew ? _orderAwaiting : orderStatus;

/// Trạng thái đơn khi BỎ khỏi đợt: Chờ giao → Mới; còn lại giữ nguyên.
String statusWhenRemoved(String orderStatus) => orderStatus == _orderAwaiting ? _orderNew : orderStatus;

/// Trạng thái đơn khi ĐỔI đợt (trong form đơn): rời đợt cũ (nếu có) rồi gán vào đợt mới (nếu có).
/// [newBatchStatus] null = bỏ khỏi đợt / không gán.
String statusWhenBatchChanged(String orderStatus, {required bool hadBatch, BatchStatus? newBatchStatus}) {
  final left = hadBatch ? statusWhenRemoved(orderStatus) : orderStatus;
  return newBatchStatus == null ? left : statusWhenAssigned(left, newBatchStatus);
}

/// Đơn hợp lệ chưa giao (Mới / Chờ giao) – cảnh báo khi đợt chuyển "Hoàn thành".
bool isUndeliveredValid(String orderStatus) => orderStatus == _orderNew || orderStatus == _orderAwaiting;

/// "DH-1, DH-2, DH-3, DH-4, DH-5 và 3 đơn khác" (tối đa [max] mã).
String listCodesShort(List<String> codes, {int max = 5}) {
  if (codes.length <= max) return codes.join(', ');
  return '${codes.take(max).join(', ')} và ${codes.length - max} đơn khác';
}

// ---------------------------------------------------------------------------
// Khách có nhiều đơn (bước 3.3b) – KHÔNG gộp dữ liệu đơn, chỉ gợi ý và nhóm khi hiển thị.
// ---------------------------------------------------------------------------

/// Đơn "chưa giao" của khách (để gợi ý khi tạo đơn mới): Mới / Chờ giao / Treo.
bool isPendingOrderStatus(String code) => code == 'new' || code == 'awaiting_delivery' || code == 'on_hold';

/// Gợi ý chính khi tạo đơn mới cho khách đang có đơn chưa giao.
enum ExistingOrderAdvice {
  /// Thêm bánh vào đơn cũ (đơn cũ chưa gán đợt hoặc đợt đang Lên đơn).
  addToExisting,

  /// Tạo đơn mới (mọi đơn cũ thuộc đợt đã Nấu bánh trở đi → đơn mới là Đơn đặt thêm).
  createNew,
}

/// [batchStatuses]: trạng thái đợt của từng đơn cũ (null = chưa gán đợt).
/// Có ít nhất 1 đơn cũ chưa gán / thuộc đợt Lên đơn → gợi ý thêm vào đơn cũ; còn lại → tạo mới.
ExistingOrderAdvice adviseForExistingOrders(Iterable<BatchStatus?> batchStatuses) =>
    batchStatuses.any(canAddToExistingOrder) ? ExistingOrderAdvice.addToExisting : ExistingOrderAdvice.createNew;

/// Đơn cũ có nên được thêm bánh vào không (chưa gán đợt hoặc đợt đang Lên đơn).
bool canAddToExistingOrder(BatchStatus? batchStatus) => batchStatus == null || batchStatus == BatchStatus.collecting;

/// Nhóm [items] theo khóa (ví dụ id khách), GIỮ thứ tự lần đầu gặp; trong nhóm giữ thứ tự gốc.
/// Dùng để đơn của cùng 1 khách đứng cạnh nhau.
List<List<T>> groupKeepingOrder<T>(Iterable<T> items, String Function(T item) keyOf) {
  final groups = <String, List<T>>{};
  for (final item in items) {
    groups.putIfAbsent(keyOf(item), () => []).add(item);
  }
  return groups.values.toList();
}

/// Đợt chọn sẵn cho form đơn mở từ 1 đợt (tham số chung `/orders/new?batch=<id>`,
/// `/orders/<id>/edit?batch=<id>` – bước 3.3c):
/// - đơn CHƯA gán đợt → lấy đợt chọn sẵn (nếu đợt đó còn nhận đơn, tức chưa Hoàn thành);
/// - đơn đã thuộc 1 đợt → GIỮ NGUYÊN đợt của nó, không tự đổi.
/// Cờ "Đơn đặt thêm" tính lại khi lưu theo trạng thái đợt mới ([lateAdditionFor]).
String? resolvePresetBatch({String? current, String? preset, BatchStatus? presetStatus}) {
  if (current != null) return current;
  if (preset == null || presetStatus == null || !presetStatus.acceptsOrders) return null;
  return preset;
}

/// Cách sắp xếp bảng "Bánh cần nấu" / topping (bước 3.3d).
enum CountSort {
  /// Theo tên tiếng Việt A→Z (mặc định).
  name('name', 'Theo tên A→Z'),

  /// Theo tổng số lượng nhiều → ít (bằng nhau thì theo tên).
  quantity('quantity', 'Theo số lượng nhiều → ít');

  const CountSort(this.code, this.label);
  final String code;
  final String label;

  static CountSort fromCode(String? code) => values.firstWhere((s) => s.code == code, orElse: () => CountSort.name);
}

/// Sắp xếp bảng số lượng theo [sort] (không đổi danh sách gốc).
List<SplitCount> sortCounts(Iterable<SplitCount> items, CountSort sort) {
  return [...items]..sort((a, b) {
    if (sort == CountSort.quantity) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) return byTotal;
    }
    return compareVietnamese(a.name, b.name);
  });
}

/// Lọc nhanh danh sách đơn trong chi tiết đợt (bước 3.6c). CHỈ ảnh hưởng danh sách đơn,
/// không ảnh hưởng các bảng tổng.
enum BatchOrderFilter {
  all('all', 'Tất cả', null),
  newOrder('new', 'Mới', 'new'),
  awaiting('awaiting', 'Chờ giao', 'awaiting_delivery'),
  delivered('delivered', 'Đã giao', 'delivered'),
  onHold('on_hold', 'Treo', 'on_hold'),
  cancelled('cancelled', 'Hủy', 'cancelled');

  const BatchOrderFilter(this.code, this.label, this.statusCode);

  /// Lưu lựa chọn trên máy.
  final String code;
  final String label;

  /// Trạng thái đơn tương ứng (null = tất cả).
  final String? statusCode;

  bool matches(String orderStatus) => statusCode == null || statusCode == orderStatus;

  static BatchOrderFilter fromCode(String? code) =>
      values.firstWhere((f) => f.code == code, orElse: () => BatchOrderFilter.all);
}

/// Số đơn của từng chip lọc (chip 0 đơn hiện mờ).
Map<BatchOrderFilter, int> countBatchOrderFilters(Iterable<String> orderStatuses) {
  final statuses = orderStatuses.toList();
  return {for (final f in BatchOrderFilter.values) f: statuses.where(f.matches).length};
}
