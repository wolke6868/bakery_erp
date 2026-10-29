import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/phone.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../batches/widgets/batch_chips.dart';
import '../data/order_repository.dart';
import '../models/order.dart';
import '../widgets/order_status_chip.dart';

/// Chi tiết đơn (cơ bản): thông tin, dòng bánh + topping, tổng tiền, nút Sửa.
/// Thanh toán (3.4) và gán Đợt (Giai đoạn 4) làm sau.
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late final Stream<Order?> _stream = const OrderRepository().watchOne(widget.orderId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final order = snapshot.data;
        if (order == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.receipt_long,
              message: 'Không tìm thấy đơn này (có thể đã bị xóa).',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(order.code),
            actions: [
              if (order.status.editable)
                IconButton(
                  tooltip: 'Sửa đơn',
                  icon: const Icon(Icons.edit),
                  onPressed: () => context.push('/orders/${order.id}/edit'),
                ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _body(context, order),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, Order order) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                order.customerName ?? '(khách đã bị xóa)',
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            OrderStatusChip(order.status),
          ],
        ),
        if (order.isLateAddition)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Align(alignment: Alignment.centerLeft, child: LateAdditionChip()),
          ),
        if (!order.status.editable)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Đơn "${order.status.label}" chỉ được xem, không sửa được.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 8),
        InfoRow(icon: Icons.phone, label: 'Số điện thoại', value: formatVnPhone(order.customerPhone)),
        InfoRow(
          icon: order.deliveryMethod == DeliveryMethod.delivery ? Icons.local_shipping : Icons.storefront,
          label: 'Hình thức nhận',
          value: order.deliveryMethod.label,
        ),
        if (order.deliveryMethod == DeliveryMethod.delivery) ...[
          InfoRow(icon: Icons.place, label: 'Địa chỉ giao', value: order.deliveryAddress),
          InfoRow(icon: Icons.delivery_dining, label: 'Người giao', value: order.shipperName),
        ],
        InfoRow(icon: Icons.event, label: 'Ngày hẹn', value: order.dueText ?? 'Chưa hẹn'),
        if (order.batchId == null)
          const InfoRow(icon: Icons.bakery_dining, label: 'Đợt bánh', value: 'Chưa gán đợt')
        else
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => context.push('/batches/${order.batchId}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.bakery_dining, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Đợt bánh', style: theme.textTheme.labelMedium),
                        const SizedBox(height: 2),
                        Text(
                          order.batchName ?? '(đợt không còn)',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: theme.colorScheme.primary),
                ],
              ),
            ),
          ),
        InfoRow(icon: Icons.notes, label: 'Ghi chú đơn', value: order.note),
        InfoRow(icon: Icons.person_outline, label: 'Người tạo', value: order.createdByName),
        const SectionTitle('Bánh'),
        for (final item in order.items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${item.quantity} × ${item.productName}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ),
                      Text(formatVnd(item.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Text('${formatVnd(item.unitPrice)} / cái'),
                  for (final t in item.toppings)
                    Text(
                      '+ ${t.toppingName} × ${t.portions} phần (${formatVnd(t.unitPrice)}/phần)',
                      style: theme.textTheme.bodySmall,
                    ),
                  if (item.note != null && item.note!.isNotEmpty)
                    Text(
                      'Ghi chú: ${item.note}',
                      style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                    ),
                ],
              ),
            ),
          ),
        const Divider(height: 24),
        Row(
          children: [
            Expanded(child: Text('Tổng đơn', style: theme.textTheme.titleLarge)),
            Text(
              formatVnd(order.total),
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Thanh toán sẽ có ở bước sau.',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
        ),
      ],
    );
  }
}
