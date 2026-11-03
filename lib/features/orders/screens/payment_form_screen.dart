import 'package:flutter/material.dart';

import '../../../core/calc/order_calc.dart';
import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../../auth/data/auth_repository.dart';
import '../data/payment_repository.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../widgets/payment_chip.dart';
import 'order_form_screen.dart' show ErrorText;

/// Mở màn ghi nhận thanh toán (thêm mới khi [payment] = null, hoặc sửa / xóa 1 lần trả).
/// Trả về true nếu đã lưu / xóa.
Future<bool?> showPaymentForm(
  BuildContext context, {
  required Order order,
  required AuthRepository auth,
  Payment? payment,
  bool prefillFull = false,
}) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PaymentFormScreen(order: order, auth: auth, payment: payment, prefillFull: prefillFull),
  ),
);

/// Ghi nhận / sửa 1 lần trả: số tiền (nút nhanh Trả đủ / Cọc 30% / Cọc 50%), hình thức
/// (mặc định Tiền mặt), ngày giờ (mặc định bây giờ), ghi chú. Chặn số tiền ≤ 0 hoặc vượt số còn
/// lại (khi sửa: số còn lại + chính số tiền đang sửa).
class PaymentFormScreen extends StatefulWidget {
  const PaymentFormScreen({super.key, required this.order, required this.auth, this.payment, this.prefillFull = false});

  final Order order;
  final AuthRepository auth;
  final Payment? payment;

  /// Tự điền số tiền "Trả đủ" (ví dụ mở từ hộp "Còn X đ chưa thu" khi giao).
  final bool prefillFull;

  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  static const _repo = PaymentRepository();

  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();

  /// Hình thức: mặc định Tiền mặt (đã chọn sẵn), đổi sang Chuyển khoản khi cần.
  PaymentMethod _method = PaymentMethod.cash;
  late DateTime _date; // ngày theo giờ Việt Nam
  late TimeOfDay _time; // giờ Việt Nam
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.payment != null;

  /// Tối đa được ghi cho lần trả này.
  int get _max =>
      maxPayment(total: widget.order.total, paid: widget.order.paidAmount, editingAmount: widget.payment?.amount ?? 0);

  @override
  void initState() {
    super.initState();
    final p = widget.payment;
    final vn = vnNow(p?.paidAt);
    _date = DateTime(vn.year, vn.month, vn.day);
    _time = TimeOfDay(hour: vn.hour, minute: vn.minute);
    if (p != null) {
      _amount.text = formatVnNumber(p.amount, maxDecimals: 0);
      _note.text = p.note ?? '';
      _method = p.method;
    } else if (widget.prefillFull && _max > 0) {
      _amount.text = formatVnNumber(_max, maxDecimals: 0);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setAmount(int value) => setState(() => _amount.text = formatVnNumber(value, maxDecimals: 0));

  Future<void> _pickDate() async {
    final today = vnToday();
    final picked = await showVnDatePicker(
      context,
      initialDate: _date,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 1),
      helpText: 'Ngày trả',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showVnTimePicker(context, initialTime: _time, helpText: 'Giờ trả');
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final userId = widget.auth.userId;
    if (_saving || userId == null || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.save(
        paymentId: widget.payment?.id,
        orderId: widget.order.id,
        amount: parseVnd(_amount.text) ?? 0,
        method: _method,
        paidAtUtc: vnToUtc(_date, _time.hour, _time.minute),
        note: _note.text,
        userId: userId,
        userName: widget.auth.displayName,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final p = widget.payment!;
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa lần trả này?',
      message: 'Xóa lần trả ${formatVnd(p.amount)} (${p.method.label}, ${p.paidAtText}). Không hoàn tác được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    await _repo.delete(p.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = widget.order;
    final max = _max;
    return FormPage(
      title: _isEdit ? 'Sửa lần trả' : 'Ghi nhận thanh toán',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        Text('${order.code} · ${order.customerName ?? ''}', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Tổng đơn ${formatVnd(order.total)} · Đã trả ${formatVnd(order.paidAmount)}\n'
          '${_isEdit ? 'Lần trả này được ghi tối đa' : 'Còn lại'}: ${formatVnd(max)}',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        formGap,
        VnNumberField(
          controller: _amount,
          kind: VnNumberKind.money,
          labelText: 'Số tiền *',
          autofocus: !_isEdit,
          onChanged: (_) => setState(() {}),
          validator: (v) => validatePaymentAmount(parseVnd(v ?? ''), max),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(label: const Text('Trả đủ'), onPressed: max > 0 ? () => _setAmount(max) : null),
            for (final percent in const [30, 50])
              ActionChip(
                label: Text('Cọc $percent%'),
                onPressed: max > 0
                    ? () {
                        final deposit = depositAmount(order.total, percent);
                        _setAmount(deposit > max ? max : deposit);
                      }
                    : null,
              ),
          ],
        ),
        formGap,
        Text('Hình thức', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        // 2 nút to; nút đang chọn tô đậm (mặc định Tiền mặt).
        Row(
          children: [
            for (final m in PaymentMethod.values) ...[
              if (m != PaymentMethod.values.first) const SizedBox(width: 8),
              Expanded(
                child: m == _method
                    ? FilledButton.icon(onPressed: () {}, icon: Icon(paymentMethodIcon(m)), label: Text(m.label))
                    : OutlinedButton.icon(
                        onPressed: () => setState(() => _method = m),
                        icon: Icon(paymentMethodIcon(m)),
                        label: Text(m.label),
                      ),
              ),
            ],
          ],
        ),
        formGap,
        Text('Ngày giờ trả', style: theme.textTheme.labelLarge),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.event, color: theme.colorScheme.primary),
            Text(
              formatDueDate(_date, hhmm(_time.hour, _time.minute)) ?? '',
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            TextButton(onPressed: _pickDate, child: const Text('Đổi ngày')),
            TextButton(onPressed: _pickTime, child: const Text('Đổi giờ')),
          ],
        ),
        formGap,
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú (ví dụ: mã chuyển khoản)'),
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 3,
        ),
        if (_error != null) ...[formGap, ErrorText(_error!)],
        if (_isEdit) ...[
          const SizedBox(height: 24),
          if (widget.payment!.createdByName != null)
            Text('Người thu: ${widget.payment!.createdByName}', style: theme.textTheme.bodySmall),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa lần trả này'),
            ),
          ),
        ],
      ],
    );
  }
}
