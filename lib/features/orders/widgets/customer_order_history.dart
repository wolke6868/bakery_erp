import 'package:flutter/material.dart';

import '../../../core/utils/vn_number.dart';
import '../data/order_repository.dart';
import '../models/order.dart';
import '../models/order_list.dart';
import 'order_list_tile.dart';

/// Lịch sử đơn của 1 khách (chi tiết khách): tổng số đơn + tổng tiền, rồi danh sách đơn
/// mới nhất trước (dòng đơn dùng chung, CÓ hiện tên đợt). Tự cập nhật.
class CustomerOrderHistory extends StatefulWidget {
  const CustomerOrderHistory({super.key, required this.customerId});

  final String customerId;

  @override
  State<CustomerOrderHistory> createState() => _CustomerOrderHistoryState();
}

class _CustomerOrderHistoryState extends State<CustomerOrderHistory> {
  late final Stream<List<Order>> _stream = const OrderRepository().watchByCustomer(widget.customerId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        final orders = snapshot.data;
        if (orders == null) return const LinearProgressIndicator();
        if (orders.isEmpty) {
          return Text('Khách chưa có đơn nào.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant));
        }
        final t = OrderTotals.of(orders);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${t.count} đơn · ${t.items} bánh · ${formatVnd(t.amount)}'
              '${t.invalidCount > 0 ? ' (${t.invalidCount} đơn Treo / Hủy không tính)' : ''}',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            // Còn phải thu của khách (đơn Hủy và tiền trả dư không tính – Order.amountDue).
            Text(
              t.due > 0 ? 'Còn phải thu: ${formatVnd(t.due)}' : 'Không còn khoản phải thu',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: t.due > 0 ? theme.colorScheme.error : Colors.green.shade800,
              ),
            ),
            const SizedBox(height: 8),
            for (final o in orders) OrderListTile(order: o),
          ],
        );
      },
    );
  }
}
