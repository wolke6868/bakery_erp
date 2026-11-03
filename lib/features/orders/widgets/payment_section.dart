import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/calc/order_calc.dart';
import '../../../core/utils/vn_number.dart';
import '../../auth/data/auth_repository.dart';
import '../data/payment_repository.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../screens/payment_form_screen.dart';
import 'payment_chip.dart';

/// Mục "Thanh toán" trong chi tiết đơn: tóm tắt Tổng / Đã trả / Còn lại + nhãn, cảnh báo trả
/// dư / đơn hủy còn tiền đã thu, các lần trả (mới nhất trước; bấm để sửa / xóa), nút
/// "Ghi nhận thanh toán" (ẩn khi đơn Đã hủy hoặc đã trả đủ).
class PaymentSection extends StatefulWidget {
  const PaymentSection({super.key, required this.order, required this.auth});

  final Order order;
  final AuthRepository auth;

  @override
  State<PaymentSection> createState() => _PaymentSectionState();
}

class _PaymentSectionState extends State<PaymentSection> {
  /// Các lần trả – NGHE 1 LẦN trong State, giữ bản mới nhất.
  StreamSubscription<List<Payment>>? _sub;
  List<Payment>? _payments;

  @override
  void initState() {
    super.initState();
    _sub = const PaymentRepository().watchByOrder(widget.order.id).listen((p) {
      if (mounted) setState(() => _payments = p);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _open({Payment? payment}) async {
    final saved = await showPaymentForm(context, order: widget.order, auth: widget.auth, payment: payment);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(payment == null ? 'Đã ghi nhận thanh toán' : 'Đã lưu lần trả')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = widget.order;
    final status = order.paymentStatus;
    final cancelled = order.status == OrderStatus.cancelled;
    final canAdd = !cancelled && order.remaining > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Thanh toán',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            PaymentChip(status),
          ],
        ),
        const SizedBox(height: 8),
        _MoneyLine('Tổng đơn', order.total),
        _MoneyLine('Đã trả', order.paidAmount),
        _MoneyLine(
          'Còn lại',
          order.remaining < 0 ? 0 : order.remaining,
          bold: true,
          color: order.amountDue > 0 ? theme.colorScheme.error : null,
        ),
        if (status == PaymentStatus.overpaid)
          _Notice(
            'Đã trả dư ${formatVnd(-order.remaining)} – hoàn tiền ngoài app rồi sửa lại lần trả.',
            background: Colors.red.shade50,
            foreground: Colors.red.shade900,
          ),
        if (cancelled && order.paidAmount > 0)
          _Notice(
            'Đơn đã Hủy. Còn ${formatVnd(order.paidAmount)} đã thu – xử lý ngoài app rồi sửa / xóa lần trả.',
            background: Colors.orange.shade50,
            foreground: Colors.orange.shade900,
          ),
        if (canAdd) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _open(),
              icon: const Icon(Icons.add_card),
              label: const Text('Ghi nhận thanh toán'),
            ),
          ),
        ],
        const SizedBox(height: 8),
        // Danh sách lần trả: dữ liệu nghe 1 lần trong State (xem _sub) – KHÔNG dùng StreamBuilder
        // với luồng giữ sẵn ở đây, vì nút / hộp cảnh báo phía trên ẩn hiện làm dời vị trí (lỗi 3.6c).
        Builder(
          builder: (context) {
            final payments = _payments;
            if (payments == null) return const LinearProgressIndicator();
            if (payments.isEmpty) {
              return Text('Chưa có lần trả nào.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in payments)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      onTap: () => _open(payment: p),
                      leading: CircleAvatar(
                        backgroundColor: paymentMethodColor(p.method).withValues(alpha: 0.12),
                        child: Icon(paymentMethodIcon(p.method), color: paymentMethodColor(p.method)),
                      ),
                      title: Text(
                        '${formatVnd(p.amount)} · ${p.method.label}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          p.paidAtText,
                          if (p.createdByName?.isNotEmpty ?? false) 'người thu: ${p.createdByName}',
                          if (p.note?.isNotEmpty ?? false) p.note!,
                        ].join('\n'),
                      ),
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MoneyLine extends StatelessWidget {
  const _MoneyLine(this.label, this.amount, {this.bold = false, this.color});

  final String label;
  final int amount;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodyLarge?.copyWith(fontWeight: bold ? FontWeight.w700 : null, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatVnd(amount), style: style),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {required this.background, required this.foreground});

  final String message;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: foreground, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
