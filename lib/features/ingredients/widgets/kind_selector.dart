import 'package:flutter/material.dart';

import '../models/ingredient.dart';

/// Mô tả ngắn từng loại nguyên liệu.
String kindDescription(IngredientKind kind) => switch (kind) {
      IngredientKind.raw => 'Mua ở chợ, dùng trực tiếp: nếp, bột, đường, trứng…',
      IngredientKind.packaging => 'Mua để gói / buộc / đóng hộp: lá chuối, dây buộc, hộp…',
      IngredientKind.semi => 'Tự làm theo mẻ từ nguyên liệu: nếp xào, nhân đậu, thịt ướp…',
    };

IconData kindIcon(IngredientKind kind) => switch (kind) {
      IngredientKind.raw => Icons.egg_outlined,
      IngredientKind.packaging => Icons.inventory_2_outlined,
      IngredientKind.semi => Icons.soup_kitchen_outlined,
    };

/// Chọn Loại: 3 ô lớn có mô tả. [lockedReason] khác null → khóa, hiện lý do.
class KindSelector extends StatelessWidget {
  const KindSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.lockedReason,
  });

  final IngredientKind value;
  final ValueChanged<IngredientKind> onChanged;
  final String? lockedReason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locked = lockedReason != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Loại *', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        for (final kind in IngredientKind.values)
          if (!locked || kind == value)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: kind == value ? colors.primaryContainer : colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: kind == value ? colors.primary : colors.outlineVariant,
                    width: kind == value ? 2 : 1,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: locked ? null : () => onChanged(kind),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(kindIcon(kind), color: colors.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(kind.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(kindDescription(kind), style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        Icon(
                          locked
                              ? Icons.lock_outline
                              : (kind == value ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        if (locked)
          Text(lockedReason!, style: TextStyle(color: colors.onSurfaceVariant)),
      ],
    );
  }
}
