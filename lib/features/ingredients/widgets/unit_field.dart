import 'package:flutter/material.dart';

import '../../../core/utils/vietnamese_text.dart';
import '../../../core/widgets/quick_pick_field.dart';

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
/// [lockedReason] khác null → khóa ô, hiện lý do. Dựng trên [QuickPickField].
class UnitField extends StatelessWidget {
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
  Widget build(BuildContext context) => QuickPickField(
    controller: controller,
    label: label,
    options: quickUnits,
    hintText: 'Ví dụ: ${quickUnits.take(3).join(', ')}',
    helperText: 'Gõ đơn vị hoặc chọn nhanh bên dưới',
    lockedReason: lockedReason,
    onChanged: onChanged,
    validator: (v) {
      final unit = v?.trim() ?? '';
      if (unit.isEmpty) return 'Hãy gõ hoặc chọn đơn vị';
      if (unit.length > 20) return 'Đơn vị quá dài (tối đa 20 ký tự)';
      return null;
    },
  );
}
