import 'package:flutter/material.dart';

import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';

/// Hộp xác nhận Treo / Hủy có ô lý do (không bắt buộc).
/// Trả về lý do ('' nếu bỏ trống) khi đồng ý, null khi bấm Không.
Future<String?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Lý do (không bắt buộc)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Không')),
          FilledButton(
            style: destructive ? FilledButton.styleFrom(backgroundColor: colors.error) : null,
            onPressed: () async {
              // Chốt chữ đang gõ dở của bộ gõ tiếng Việt trước khi đọc.
              FocusManager.instance.primaryFocus?.unfocus();
              await WidgetsBinding.instance.endOfFrame;
              if (context.mounted) Navigator.of(context).pop(controller.text);
            },
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  ).whenComplete(controller.dispose);
}

/// Lựa chọn khi giao đơn còn tiền chưa thu.
enum UnpaidDeliveryChoice { recordPayment, deliverAnyway }

/// "Còn X đ chưa thu" trước khi giao: Ghi nhận thanh toán / Vẫn giao / Không (null).
Future<UnpaidDeliveryChoice?> showUnpaidDeliveryDialog(BuildContext context, int due) =>
    showDialog<UnpaidDeliveryChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Còn ${formatVnd(due)} chưa thu'),
        content: const Text('Đơn chưa trả đủ. Ghi nhận thanh toán trước khi giao, hay vẫn giao?'),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Không')),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(UnpaidDeliveryChoice.deliverAnyway),
            child: const Text('Vẫn giao'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(UnpaidDeliveryChoice.recordPayment),
            child: const Text('Ghi nhận thanh toán'),
          ),
        ],
      ),
    );

/// Xác nhận "Đã giao" với ngày giờ giao (mặc định bây giờ, sửa được).
/// Trả về thời điểm giao (UTC), hoặc null khi bấm Không.
Future<DateTime?> showDeliveredDialog(BuildContext context, {String title = 'Đã giao đơn này?'}) {
  final now = vnNow();
  var date = DateTime(now.year, now.month, now.day);
  var time = TimeOfDay(hour: now.hour, minute: now.minute);
  return showDialog<DateTime>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Giao lúc:'),
            const SizedBox(height: 4),
            Text(
              formatDueDate(date, hhmm(time.hour, time.minute)) ?? '',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () async {
                    final today = vnToday();
                    final picked = await showVnDatePicker(
                      context,
                      initialDate: date,
                      firstDate: DateTime(today.year - 1),
                      lastDate: today,
                      helpText: 'Ngày giao',
                    );
                    if (picked != null) setState(() => date = picked);
                  },
                  child: const Text('Đổi ngày'),
                ),
                TextButton(
                  onPressed: () async {
                    final picked = await showVnTimePicker(context, initialTime: time, helpText: 'Giờ giao');
                    if (picked != null) setState(() => time = picked);
                  },
                  child: const Text('Đổi giờ'),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Không')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(vnToUtc(date, time.hour, time.minute)),
            child: const Text('Đã giao'),
          ),
        ],
      ),
    ),
  );
}
