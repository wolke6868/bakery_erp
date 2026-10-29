import 'package:flutter/material.dart';

import '../models/order.dart';

/// Nhãn trạng thái đơn có màu.
class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip(this.status, {super.key});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.newOrder => (Colors.blue.shade50, Colors.blue.shade800),
      OrderStatus.awaitingDelivery => (Colors.amber.shade100, Colors.brown.shade800),
      OrderStatus.delivered => (Colors.green.shade50, Colors.green.shade800),
      OrderStatus.onHold => (Colors.grey.shade200, Colors.grey.shade800),
      OrderStatus.cancelled => (Colors.red.shade50, Colors.red.shade800),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}
