import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/order_status_flow.dart';
import '../../../core/utils/phone.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../batches/widgets/batch_chips.dart';
import '../data/order_repository.dart';
import '../models/order.dart';
import '../widgets/order_status_chip.dart';
import '../widgets/payment_section.dart';
import '../widgets/status_dialogs.dart';
import 'payment_form_screen.dart';

/// Chi tiết đơn: thông tin, nút chuyển trạng thái (chỉ nút hợp lệ), dòng bánh + topping, tổng tiền,
/// thanh toán, nút Sửa (Mới / Chờ giao / Treo), Xóa (chỉ khi chưa có thanh toán).
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId, required this.auth});

  final String orderId;
  final AuthRepository auth;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  static const _repo = OrderRepository();

  late final Stream<Order?> _stream = _repo.watchOne(widget.orderId);
  bool _busy = false;

  /// Bấm 1 nút chuyển trạng thái: hỏi xác nhận (kèm lý do / ngày giờ giao / tiền chưa thu) rồi lưu.
  Future<void> _apply(Order order, OrderAction action) async {
    DateTime? deliveredAt;
    String? note;
    switch (action) {
      case OrderAction.deliver:
        if (order.amountDue > 0) {
          final choice = await showUnpaidDeliveryDialog(context, order.amountDue);
          if (choice == null || !mounted) return;
          if (choice == UnpaidDeliveryChoice.recordPayment) {
            final saved = await showPaymentForm(context, order: order, auth: widget.auth, prefillFull: true);
            if (saved != true || !mounted) return;
          }
        }
        deliveredAt = await showDeliveredDialog(context);
        if (deliveredAt == null) return;
      case OrderAction.hold || OrderAction.cancel:
        note = await showReasonDialog(
          context,
          title: action == OrderAction.hold ? 'Treo đơn này?' : 'Hủy đơn này?',
          message: action == OrderAction.hold
              ? 'Đơn Treo vẫn giữ trong đợt nhưng KHÔNG tính vào tổng bánh, tiền, nguyên liệu. Sửa được.'
              : 'Đơn Hủy vẫn giữ trong đợt nhưng KHÔNG tính vào tổng; chỉ xem, không sửa được. '
                    'Khôi phục được về Mới.${order.paidAmount > 0 ? '\n\nĐã thu ${formatVnd(order.paidAmount)} – hoàn tiền xử lý ngoài app.' : ''}',
          confirmLabel: action == OrderAction.hold ? 'Treo' : 'Hủy đơn',
          destructive: action == OrderAction.cancel,
        );
        if (note == null) return;
      default:
        final ok = await showConfirmDialog(
          context,
          title: '${action.label}?',
          message: switch (action) {
            OrderAction.toAwaiting => 'Đơn chuyển sang "Chờ giao".',
            OrderAction.backToNew => 'Đơn chuyển về "Mới".',
            OrderAction.undoDelivery => 'Đơn về lại "Chờ giao" và xóa giờ giao. Dùng khi bấm nhầm.',
            OrderAction.reopen => 'Mở lại đơn Treo – đơn về "Mới", tính vào tổng như bình thường.',
            OrderAction.restore => 'Khôi phục đơn đã Hủy – đơn về "Mới", tính vào tổng như bình thường.',
            _ => '',
          },
          confirmLabel: action.label,
        );
        if (!ok) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.changeStatus(order.id, action, deliveredAtUtc: deliveredAt, note: note);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Đơn đã chuyển "${OrderStatus.fromCode(action.target).label}"')));
      }
    } on StateError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Order order) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa đơn ${order.code}?',
      message: 'Xóa hẳn đơn kèm các dòng bánh. Không hoàn tác được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    try {
      await _repo.delete(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã xóa đơn ${order.code}')));
      context.pop();
    } on StateError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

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
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: _body(context, order)),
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
        if (order.status == OrderStatus.delivered && order.deliveredAt != null)
          InfoRow(icon: Icons.task_alt, label: 'Đã giao lúc', value: formatVnDateTime(order.deliveredAt!)),
        if ((order.status == OrderStatus.onHold || order.status == OrderStatus.cancelled) &&
            (order.statusNote?.isNotEmpty ?? false))
          InfoRow(
            icon: Icons.info_outline,
            label: order.status == OrderStatus.onHold ? 'Lý do treo' : 'Lý do hủy',
            value: order.statusNote,
          ),
        const SizedBox(height: 8),
        // Nút chuyển trạng thái: CHỈ nút hợp lệ (lib/core/calc/order_status_flow.dart).
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final action in allowedActions(order.status.code))
              action == OrderAction.cancel
                  ? OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                      onPressed: _busy ? null : () => _apply(order, action),
                      child: Text(action.label),
                    )
                  : (action == OrderAction.deliver || action == OrderAction.toAwaiting)
                  ? FilledButton(onPressed: _busy ? null : () => _apply(order, action), child: Text(action.label))
                  : OutlinedButton(onPressed: _busy ? null : () => _apply(order, action), child: Text(action.label)),
          ],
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
            Text(formatVnd(order.total), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 24),
        PaymentSection(order: order, auth: widget.auth),
        // Xóa đơn: CHỈ khi chưa có lần trả nào (repository kiểm tra lại trong transaction).
        const SizedBox(height: 32),
        if (order.paidAmount == 0)
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: _busy ? null : () => _delete(order),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa đơn'),
            ),
          )
        else
          Text(
            'Đơn đã có thanh toán – hãy Hủy thay vì xóa.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}
