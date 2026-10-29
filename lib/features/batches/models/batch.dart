import '../../../core/calc/batch_calc.dart';
import '../../../core/utils/vn_date.dart';
import '../../orders/models/order.dart';

/// Đợt bánh (batches). Chỉ có tên, trạng thái, ngày giao dự kiến, ghi chú.
class Batch {
  const Batch({
    required this.id,
    required this.storeId,
    required this.name,
    required this.status,
    this.expectedDate,
    this.note,
    this.createdAt,
  });

  factory Batch.fromRow(Map<String, dynamic> r) => Batch(
    id: r['id'] as String,
    storeId: r['store_id'] as String? ?? '',
    name: r['name'] as String? ?? '',
    status: BatchStatus.fromCode(r['status'] as String?),
    expectedDate: parseDateKey(r['expected_delivery_date'] as String?),
    note: r['note'] as String?,
    createdAt: r['created_at'] as String?,
  );

  final String id;
  final String storeId;
  final String name;
  final BatchStatus status;

  /// Ngày giao dự kiến (không bắt buộc).
  final DateTime? expectedDate;
  final String? note;

  /// Server đặt khi đồng bộ; đợt vừa tạo trên máy thì null.
  final String? createdAt;

  /// "Thứ Bảy, 24/10" hoặc null.
  String? get expectedText => formatDueDate(expectedDate, null);
}

/// Đợt kèm toàn bộ đơn của nó (kể cả Treo / Hủy) và bảng tổng hợp.
class BatchWithOrders {
  BatchWithOrders(this.batch, this.orders) : summary = summarizeBatch(orders.map((o) => o.batchInput));

  final Batch batch;
  final List<Order> orders;

  /// Tổng hợp CHỈ đơn hợp lệ (lib/core/calc/batch_calc.dart).
  final BatchSummary summary;
}
