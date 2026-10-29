import 'package:flutter/material.dart';

import '../../../core/calc/batch_calc.dart';
import '../models/order.dart';
import 'order_labels.dart';

/// Người dùng chọn gì trong hộp "Khách đang có đơn chưa giao".
class ExistingOrdersChoice {
  const ExistingOrdersChoice.addTo(String this.orderId);
  const ExistingOrdersChoice.createNew() : orderId = null;

  /// Đơn cũ để mở màn sửa; null = tạo đơn mới.
  final String? orderId;
}

/// Hộp gợi ý khi TẠO đơn mới cho khách đang có đơn chưa giao (KHÔNG gộp dữ liệu đơn).
/// Gợi ý chính theo [adviseForExistingOrders]; người dùng luôn chọn được cả 2 nút.
/// Đóng hộp (bấm ra ngoài) = null → tiếp tục tạo đơn mới.
Future<ExistingOrdersChoice?> showExistingOrdersDialog(
  BuildContext context, {
  required String customerName,
  required List<Order> orders,
  bool hasDraftLines = false,
}) => showDialog<ExistingOrdersChoice>(
  context: context,
  builder: (_) => _ExistingOrdersDialog(customerName: customerName, orders: orders, hasDraftLines: hasDraftLines),
);

class _ExistingOrdersDialog extends StatefulWidget {
  const _ExistingOrdersDialog({required this.customerName, required this.orders, required this.hasDraftLines});

  final String customerName;
  final List<Order> orders;
  final bool hasDraftLines;

  @override
  State<_ExistingOrdersDialog> createState() => _ExistingOrdersDialogState();
}

class _ExistingOrdersDialogState extends State<_ExistingOrdersDialog> {
  late final ExistingOrderAdvice _advice = adviseForExistingOrders(widget.orders.map((o) => o.batchStatus));

  /// Đơn được chọn để thêm vào: mặc định đơn đầu tiên nên thêm vào được.
  late String _selected = widget.orders
      .firstWhere((o) => canAddToExistingOrder(o.batchStatus), orElse: () => widget.orders.first)
      .id;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final addFirst = _advice == ExistingOrderAdvice.addToExisting;
    final many = widget.orders.length > 1;
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);

    final addButton = addFirst
        ? FilledButton(
            onPressed: () => Navigator.of(context).pop(ExistingOrdersChoice.addTo(_selected)),
            child: const Text('Thêm vào đơn cũ'),
          )
        : OutlinedButton(
            onPressed: () => Navigator.of(context).pop(ExistingOrdersChoice.addTo(_selected)),
            child: const Text('Thêm vào đơn cũ'),
          );
    final newButton = addFirst
        ? OutlinedButton(
            onPressed: () => Navigator.of(context).pop(const ExistingOrdersChoice.createNew()),
            child: const Text('Tạo đơn mới'),
          )
        : FilledButton(
            onPressed: () => Navigator.of(context).pop(const ExistingOrdersChoice.createNew()),
            child: const Text('Tạo đơn mới'),
          );

    return AlertDialog(
      title: Text('${widget.customerName} đang có ${widget.orders.length} đơn chưa giao'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                addFirst
                    ? 'Nên thêm bánh vào đơn cũ${many ? ' (chọn đơn bên dưới)' : ''} thay vì tạo đơn mới.'
                    : 'Đợt đã bắt đầu nấu – tạo đơn mới để số bánh này được tính là Đơn đặt thêm.',
                style: addFirst ? null : TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final o in widget.orders)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: o.id == _selected && many ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                      width: o.id == _selected && many ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: many ? () => setState(() => _selected = o.id) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (many) ...[
                            Icon(
                              o.id == _selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                OrderLabels(order: o, showAllStatuses: true),
                                const SizedBox(height: 4),
                                Text('${o.itemCount} bánh: ${o.itemsText}', style: muted),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (widget.hasDraftLines)
                Text(
                  'Lưu ý: các dòng bánh đang nhập ở đơn mới sẽ KHÔNG được chuyển sang đơn cũ.',
                  style: muted.copyWith(fontStyle: FontStyle.italic),
                ),
            ],
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      actions: addFirst ? [newButton, addButton] : [addButton, newButton],
    );
  }
}
