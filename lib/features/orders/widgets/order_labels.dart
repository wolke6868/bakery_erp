import 'package:flutter/material.dart';

import '../../../core/theme/batch_palette.dart';
import '../../batches/widgets/batch_chips.dart';
import '../models/order.dart';
import 'order_status_chip.dart';

/// Nhãn của 1 dòng đơn – dùng THỐNG NHẤT ở mọi nơi hiện dòng đơn
/// (tab Đơn hàng, Gom đơn, chi tiết đợt, sau này lịch sử đơn của khách):
/// - Đã gán đợt: nhãn MÀU CỦA ĐỢT ghi TÊN ĐỢT (thay cho nhãn "Mới"); chưa gán: nhãn xám "Chưa gán đợt".
/// - Đơn đặt thêm: nhãn cam.
/// - Trạng thái khác "Mới" (Chờ giao, Đã giao, Treo, Hủy): thêm nhãn trạng thái.
class OrderLabels extends StatelessWidget {
  const OrderLabels({super.key, required this.order, this.showBatch = true, this.showAllStatuses = false});

  final Order order;

  /// Ẩn nhãn đợt (ví dụ trong chi tiết đợt – đã biết đợt nào).
  final bool showBatch;

  /// Hiện cả nhãn "Mới" (ví dụ hộp gợi ý đơn cũ – cần biết rõ trạng thái).
  final bool showAllStatuses;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        if (showBatch)
          order.batchId == null
              ? _Label('Chưa gán đợt', unassignedColor.header, unassignedColor.ink, Icons.inbox_outlined)
              : _Label(
                  order.batchName ?? '(đợt không còn)',
                  order.batchColor!.header,
                  order.batchColor!.ink,
                  Icons.bakery_dining,
                ),
        if (order.isLateAddition) const LateAdditionChip(),
        if (showAllStatuses || order.status != OrderStatus.newOrder) OrderStatusChip(order.status),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, this.background, this.foreground, this.icon);

  final String text;
  final Color background;
  final Color foreground;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: foreground, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
