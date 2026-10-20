import 'package:flutter/material.dart';

import '../../../core/utils/vietnamese_text.dart';

/// Gộp đơn vị mặc định + đơn vị cửa hàng đã dùng: mặc định đứng trước,
/// không trùng (không phân biệt hoa thường, bỏ khoảng trắng thừa).
List<String> mergeUnits(List<String> defaults, List<String> used) {
  final seen = <String>{};
  return [
    for (final unit in [...defaults, ...used])
      if (cleanName(unit).isNotEmpty && seen.add(nameKey(unit))) cleanName(unit),
  ];
}

/// Ô đơn vị: gõ trực tiếp, hoặc bấm chọn nhanh (g, ml, kg, hộp... và các đơn vị
/// cửa hàng đã dùng). Nút "Khác…" xóa ô và đưa con trỏ vào để gõ đơn vị mới.
/// [lockedReason] khác null → khóa ô, hiện lý do.
class UnitField extends StatefulWidget {
  const UnitField({
    super.key,
    required this.controller,
    required this.label,
    required this.quickUnits,
    this.lockedReason,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final List<String> quickUnits;
  final String? lockedReason;
  final VoidCallback? onChanged;

  @override
  State<UnitField> createState() => _UnitFieldState();
}

class _UnitFieldState extends State<UnitField> {
  final _focus = FocusNode();

  bool get _locked => widget.lockedReason != null;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _pick(String unit) {
    widget.controller.text = unit;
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
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'Ví dụ: ${widget.quickUnits.take(3).join(', ')}',
            helperText: _locked ? null : 'Gõ đơn vị hoặc chọn nhanh bên dưới',
            suffixIcon: _locked ? const Icon(Icons.lock_outline) : null,
          ),
          textInputAction: TextInputAction.next,
          onChanged: (_) => widget.onChanged?.call(),
          validator: (v) {
            final unit = v?.trim() ?? '';
            if (unit.isEmpty) return 'Hãy gõ hoặc chọn đơn vị';
            if (unit.length > 20) return 'Đơn vị quá dài (tối đa 20 ký tự)';
            return null;
          },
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
              final isQuick = widget.quickUnits.any((u) => nameKey(u) == current);
              return Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final unit in widget.quickUnits)
                    ChoiceChip(
                      label: Text(unit),
                      selected: nameKey(unit) == current,
                      onSelected: (_) => _pick(unit),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.edit, size: 18),
                    label: const Text('Khác…'),
                    // Sáng lên khi đang gõ một đơn vị không có trong danh sách.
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
