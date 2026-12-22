import 'package:flutter/material.dart';

import '../platform/share_text.dart';

/// Bảng "Gửi tổng kết" (bước 6.2): (tùy chọn) ô tick chọn phần → XEM TRƯỚC nội dung (tự cập nhật
/// khi tick) → "Chia sẻ" (menu chia sẻ của máy; không hỗ trợ thì sao chép) / "Sao chép".
/// [options] rỗng = không có ô tick. [onChanged]: lưu lựa chọn (ví dụ nhớ trên máy).
Future<void> showSharePreviewSheet<T>(
  BuildContext context, {
  required String title,
  required String Function(Set<T> selected) buildText,
  List<T> options = const [],
  Set<T> initial = const {},
  String Function(T option)? labelOf,
  void Function(Set<T> selected)? onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _SharePreviewSheet<T>(
    title: title,
    buildText: buildText,
    options: options,
    initial: initial,
    labelOf: labelOf,
    onChanged: onChanged,
  ),
);

class _SharePreviewSheet<T> extends StatefulWidget {
  const _SharePreviewSheet({
    required this.title,
    required this.buildText,
    required this.options,
    required this.initial,
    required this.labelOf,
    required this.onChanged,
  });

  final String title;
  final String Function(Set<T> selected) buildText;
  final List<T> options;
  final Set<T> initial;
  final String Function(T option)? labelOf;
  final void Function(Set<T> selected)? onChanged;

  @override
  State<_SharePreviewSheet<T>> createState() => _SharePreviewSheetState<T>();
}

class _SharePreviewSheetState<T> extends State<_SharePreviewSheet<T>> {
  late final Set<T> _selected = {...widget.initial};

  void _toggle(T option, bool on) {
    setState(() => on ? _selected.add(option) : _selected.remove(option));
    widget.onChanged?.call({..._selected});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.buildText(_selected);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Gửi vào nhóm Zalo nội bộ của quán (không gửi cho khách).',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (widget.options.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final o in widget.options)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _selected.contains(o),
                onChanged: (v) => _toggle(o, v ?? false),
                title: Text(widget.labelOf?.call(o) ?? '$o'),
              ),
          ],
          const SizedBox(height: 8),
          Text('Xem trước', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(text, key: const ValueKey('share_preview_text')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => shareOrCopy(context, text),
                  icon: const Icon(Icons.share),
                  label: const Text('Chia sẻ'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => copyText(context, text, message: 'Đã sao chép – dán vào Zalo'),
                  icon: const Icon(Icons.copy),
                  label: const Text('Sao chép'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
