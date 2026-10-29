import 'package:flutter/material.dart';

import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';

/// Ngày hẹn + giờ hẹn (đều không bắt buộc): nút nhanh "Hôm nay", "Ngày mai",
/// chọn ngày (lịch tiếng Việt, tuần bắt đầu Thứ Hai), chọn giờ 24h.
/// Hiển thị "Thứ Bảy, 25/10 – 14:30".
class DueDateSection extends StatelessWidget {
  const DueDateSection({
    super.key,
    required this.date,
    required this.time,
    required this.onChanged,
    this.enabled = true,
  });

  final DateTime? date;

  /// "HH:mm" hoặc null.
  final String? time;
  final void Function(DateTime? date, String? time) onChanged;
  final bool enabled;

  Future<void> _pickDate(BuildContext context) async {
    final today = vnToday();
    final picked = await showVnDatePicker(
      context,
      initialDate: date ?? today,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 2),
      helpText: 'Chọn ngày hẹn',
    );
    if (picked != null) onChanged(picked, time);
  }

  Future<void> _pickTime(BuildContext context) async {
    final current = time;
    final initial = isValidHhMm(current)
        ? TimeOfDay(hour: int.parse(current!.substring(0, 2)), minute: int.parse(current.substring(3)))
        : const TimeOfDay(hour: 9, minute: 0);
    final picked = await showVnTimePicker(context, initialTime: initial, helpText: 'Chọn giờ hẹn');
    if (picked != null) onChanged(date, hhmm(picked.hour, picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = vnToday();
    final tomorrow = today.add(const Duration(days: 1));
    final text = formatDueDate(date, time);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.event, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text ?? 'Chưa hẹn ngày',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: text == null ? FontWeight.normal : FontWeight.w700,
                  color: text == null ? theme.colorScheme.onSurfaceVariant : null,
                ),
              ),
            ),
            if (date != null && enabled)
              IconButton(
                tooltip: 'Bỏ ngày hẹn',
                onPressed: () => onChanged(null, null),
                icon: const Icon(Icons.clear),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: const Text('Hôm nay'),
              selected: date == today,
              onSelected: enabled ? (_) => onChanged(today, time) : null,
            ),
            ChoiceChip(
              label: const Text('Ngày mai'),
              selected: date == tomorrow,
              onSelected: enabled ? (_) => onChanged(tomorrow, time) : null,
            ),
            ActionChip(
              avatar: const Icon(Icons.calendar_month, size: 18),
              label: const Text('Chọn ngày…'),
              onPressed: enabled ? () => _pickDate(context) : null,
            ),
            if (date != null)
              ActionChip(
                avatar: const Icon(Icons.schedule, size: 18),
                label: Text(time == null ? 'Thêm giờ' : 'Đổi giờ'),
                onPressed: enabled ? () => _pickTime(context) : null,
              ),
            if (date != null && time != null)
              ActionChip(
                label: const Text('Bỏ giờ'),
                onPressed: enabled ? () => onChanged(date, null) : null,
              ),
          ],
        ),
      ],
    );
  }
}
