// BẢNG CHUYỂN TRẠNG THÁI ĐƠN (bước 3.6) – hàm thuần, không phụ thuộc giao diện / database.
// Giao diện CHỈ hiện nút hợp lệ (allowedActions); repository kiểm tra lại trong transaction.
//
//   Mới       → Chờ giao / Treo / Hủy
//   Chờ giao  → Đã giao / Treo / Hủy / Về Mới
//   Đã giao   → Hoàn tác (về Chờ giao, xóa delivered_at)
//   Treo      → Mở lại (về Mới) / Hủy
//   Đã hủy    → Khôi phục (về Mới)
//
// Đi kèm: "Đã giao" ghi delivered_at; Treo / Hủy lưu lý do (status_note, không bắt buộc);
// trạng thái khác thì xóa lý do; rời "Đã giao" thì xóa delivered_at.
// Không đổi cờ "Đơn đặt thêm" khi đổi trạng thái đơn.

/// Mã trạng thái đơn (orders.status).
const statusNew = 'new';
const statusAwaiting = 'awaiting_delivery';
const statusDelivered = 'delivered';
const statusOnHold = 'on_hold';
const statusCancelled = 'cancelled';

/// Một nút chuyển trạng thái.
enum OrderAction {
  toAwaiting('Chuyển Chờ giao', statusAwaiting),
  deliver('Đã giao', statusDelivered),
  hold('Treo', statusOnHold),
  cancel('Hủy đơn', statusCancelled),
  backToNew('Về Mới', statusNew),
  undoDelivery('Hoàn tác giao', statusAwaiting),
  reopen('Mở lại', statusNew),
  restore('Khôi phục', statusNew);

  const OrderAction(this.label, this.target);

  /// Chữ trên nút.
  final String label;

  /// Trạng thái sau khi bấm.
  final String target;

  /// Nút cần ô lý do (Treo / Hủy).
  bool get asksReason => this == hold || this == cancel;
}

/// Các nút hợp lệ từ trạng thái [status] (theo thứ tự hiển thị).
List<OrderAction> allowedActions(String status) => switch (status) {
  statusNew => const [OrderAction.toAwaiting, OrderAction.hold, OrderAction.cancel],
  statusAwaiting => const [OrderAction.deliver, OrderAction.hold, OrderAction.cancel, OrderAction.backToNew],
  statusDelivered => const [OrderAction.undoDelivery],
  statusOnHold => const [OrderAction.reopen, OrderAction.cancel],
  statusCancelled => const [OrderAction.restore],
  _ => const [],
};

/// Nút [action] có hợp lệ từ trạng thái [status] không.
bool canApply(String status, OrderAction action) => allowedActions(status).contains(action);

/// Các cột thay đổi khi bấm 1 nút.
class StatusChange {
  const StatusChange({required this.status, required this.deliveredAt, required this.statusNote});

  final String status;

  /// Thời điểm giao (UTC) – chỉ có khi về "Đã giao", còn lại null (xóa).
  final DateTime? deliveredAt;

  /// Lý do – chỉ có khi Treo / Hủy và người dùng có nhập, còn lại null (xóa).
  final String? statusNote;
}

/// Tính các cột mới khi bấm [action]. [deliveredAtUtc]: thời điểm giao (mặc định = [now]);
/// [note]: lý do Treo / Hủy (bỏ khoảng trắng; rỗng → null).
StatusChange applyAction(OrderAction action, {required DateTime now, DateTime? deliveredAtUtc, String? note}) {
  final cleanNote = note?.trim();
  return StatusChange(
    status: action.target,
    deliveredAt: action.target == statusDelivered ? (deliveredAtUtc ?? now).toUtc() : null,
    statusNote: action.asksReason && cleanNote != null && cleanNote.isNotEmpty ? cleanNote : null,
  );
}
