import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/order_calc.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../batches/widgets/batch_chips.dart';
import '../models/order.dart';
import '../models/order_list.dart';
import 'order_labels.dart';
import 'payment_chip.dart';

/// Dòng đơn dùng chung (tab Đơn hàng, lịch sử đơn của khách): tên khách (KHÔNG hiện mã đơn),
/// ngày giờ hẹn (ĐỎ nếu quá hẹn mà chưa giao), Giao tận nơi / Khách tới lấy, số bánh,
/// tổng tiền, nhãn (order_labels), người tạo. Bấm → chi tiết đơn.
class OrderListTile extends StatelessWidget {
  const OrderListTile({super.key, required this.order, this.showBatch = true, this.background});

  final Order order;

  /// Hiện nhãn tên đợt (trong nhóm đợt của tab Đơn hàng thì không lặp lại).
  final bool showBatch;

  /// Nền dòng (tab Đơn hàng: tông dòng của màu đợt). null = nền thẻ mặc định.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final overdue = isOverdue(order);
    final delivery = order.deliveryMethod == DeliveryMethod.delivery;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: background,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/orders/${order.id}'),
        // Đơn đặt thêm: vạch cam dọc bên trái (nền vẫn theo màu đợt) + nhãn cam.
        child: Container(
          decoration: order.isLateAddition
              ? BoxDecoration(
                  border: Border(left: BorderSide(color: lateAdditionColor, width: 5)),
                )
              : null,
          padding: EdgeInsets.fromLTRB(order.isLateAddition ? 9 : 12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      order.customerName ?? '(khách đã bị xóa)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatVnd(order.total),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    delivery ? Icons.local_shipping : Icons.storefront,
                    size: 16,
                    color: muted,
                    semanticLabel: order.deliveryMethod.label,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.dueText ?? 'Chưa hẹn ngày',
                      style: TextStyle(
                        color: overdue ? theme.colorScheme.error : muted,
                        fontWeight: overdue ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                  Text('${order.itemCount} bánh', style: TextStyle(color: muted)),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OrderLabels(order: order, showBatch: showBatch),
                  // Thanh toán: bỏ qua đơn Hủy chưa thu đồng nào (không còn gì để theo dõi).
                  if (!(order.status == OrderStatus.cancelled && order.paidAmount == 0))
                    PaymentChip(order.paymentStatus),
                  if (order.amountDue > 0 && order.paymentStatus != PaymentStatus.paid)
                    Text(
                      'Còn ${formatVnd(order.amountDue)}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme.colorScheme.error),
                    ),
                ],
              ),
              // Đã giao: ngày giao; Treo / Hủy: lý do (rút gọn 1 dòng) nếu có.
              if (order.status == OrderStatus.delivered && order.deliveredAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Đã giao: ${formatVnDateTime(order.deliveredAt!)}',
                    style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w600),
                  ),
                ),
              if ((order.status == OrderStatus.onHold || order.status == OrderStatus.cancelled) &&
                  (order.statusNote?.isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Lý do ${order.status == OrderStatus.onHold ? 'treo' : 'hủy'}: ${order.statusNote}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontStyle: FontStyle.italic),
                  ),
                ),
              // KHÔNG hiện mã đơn trên dòng (mã vẫn có trong chi tiết đơn và vẫn tìm được theo mã).
              if (order.createdByName?.isNotEmpty ?? false) ...[
                const SizedBox(height: 4),
                Text('tạo bởi ${order.createdByName}', style: theme.textTheme.bodySmall?.copyWith(color: muted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
