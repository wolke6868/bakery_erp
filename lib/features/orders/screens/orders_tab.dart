import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../stores/data/store_session.dart';
import '../data/order_repository.dart';
import '../models/order.dart';
import '../widgets/order_status_chip.dart';

/// Tab Đơn hàng: danh sách đơn đơn giản (mã, khách, ngày hẹn, tổng tiền, trạng thái)
/// + nút "+" tạo đơn. Lọc / tìm làm ở bước 3.3.
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key, required this.session});

  final StoreSession session;

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  static const _repo = OrderRepository();

  String? _storeId;
  Stream<List<Order>>? _stream;

  Stream<List<Order>> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchAll(storeId);
    }
    return _stream!;
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    if (store == null) return const SizedBox.shrink();
    return Scaffold(
      body: StreamBuilder(
        stream: _streamFor(store.storeId),
        builder: (context, snapshot) {
          final orders = snapshot.data;
          if (orders == null) return const Center(child: CircularProgressIndicator());
          if (orders.isEmpty) {
            return const CatalogEmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'Chưa có đơn nào.\nBấm nút + để tạo đơn.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) => _OrderCard(order: orders[i]),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Tạo đơn',
        onPressed: () => context.push('/orders/new'),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/orders/${order.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.customerName ?? '(khách đã bị xóa)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OrderStatusChip(order.status),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    order.deliveryMethod == DeliveryMethod.delivery ? Icons.local_shipping : Icons.storefront,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.dueText ?? 'Chưa hẹn ngày',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(order.code, style: theme.textTheme.bodySmall),
                  ),
                  Text(
                    formatVnd(order.total),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
