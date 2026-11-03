import 'package:flutter/material.dart';

import '../utils/vietnamese_text.dart';

/// Ô GÕ TAY + hàng nút CHỌN NHANH bên dưới (dùng chung: ô đơn vị, tên chi phí…).
/// - Ô gõ luôn hiện ở trên cùng, rõ ràng (quy ước: ô có gợi ý chọn nhanh luôn phải có ô gõ tay).
/// - Bấm nút chọn nhanh → điền vào ô (vẫn sửa tiếp được); nút khớp chữ trong ô thì sáng lên
///   (so không phân biệt hoa thường, bỏ khoảng trắng thừa – nameKey).
/// - "Khác…": xóa ô và đưa con trỏ vào để gõ; sáng lên khi chữ trong ô không có trong danh sách.
/// [lockedReason] khác null → khóa ô, ẩn nút chọn nhanh, hiện lý do.
class QuickPickField extends StatefulWidget {
  const QuickPickField({
    super.key,
    required this.controller,
    required this.label,
    required this.options,
    this.hintText,
    this.helperText,
    this.validator,
    this.lockedReason,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final List<String> options;
  final String? hintText;
  final String? helperText;
  final FormFieldValidator<String>? validator;
  final String? lockedReason;
  final bool autofocus;
  final TextCapitalization textCapitalization;
  final VoidCallback? onChanged;

  @override
  State<QuickPickField> createState() => _QuickPickFieldState();
}

class _QuickPickFieldState extends State<QuickPickField> {
  final _focus = FocusNode();

  bool get _locked => widget.lockedReason != null;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _pick(String option) {
    widget.controller.text = option;
    widget.onChanged?.call();
  }

  /// "Khác…": xóa ô và đưa con trỏ vào để gõ.
  void _typeOther() {
    widget.controller.clear();
    widget.onChanged?.call();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          enabled: !_locked,
          autofocus: widget.autofocus && !_locked,
          textCapitalization: widget.textCapitalization,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hintText,
            // Gợi ý mờ luôn hiện khi ô trống (không cần bấm vào ô mới thấy).
            floatingLabelBehavior: widget.hintText == null ? null : FloatingLabelBehavior.always,
            helperText: _locked ? null : widget.helperText,
            suffixIcon: _locked ? const Icon(Icons.lock_outline) : const Icon(Icons.edit_outlined),
          ),
          textInputAction: TextInputAction.next,
          onChanged: (_) => widget.onChanged?.call(),
          validator: widget.validator,
        ),
        if (_locked)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(widget.lockedReason!, style: TextStyle(color: colors.onSurfaceVariant)),
          )
        else ...[
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: widget.controller,
            builder: (context, value, _) {
              final current = nameKey(value.text);
              final isQuick = widget.options.any((o) => nameKey(o) == current);
              return Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final option in widget.options)
                    ChoiceChip(
                      label: Text(option),
                      selected: nameKey(option) == current,
                      onSelected: (_) => _pick(option),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.edit, size: 18),
                    label: const Text('Khác…'),
                    // Sáng lên khi đang gõ chữ không có trong danh sách.
                    selected: current.isNotEmpty && !isQuick,
                    showCheckmark: false,
                    onSelected: (_) => _typeOther(),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}
