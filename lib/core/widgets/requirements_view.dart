import 'package:flutter/material.dart';

import '../calc/calc_format.dart';
import '../calc/recipe_calc.dart';
import 'striped_table.dart';

/// Hiện kết quả bộ tính, dùng cho Thử tính (Bánh / Topping / Bán thành phẩm), Nguyên liệu
/// dự kiến của Đợt, sau này Cần mua:
/// - Cảnh báo thiếu dữ liệu (màu cam) ở trên.
/// - 1 BẢNG SỌC duy nhất: Nguyên liệu, rồi Vật tư nối tiếp (ngăn bằng dòng mảnh "Vật tư").
///   Mỗi phần sắp theo [sortPinnedThenName]: nguyên liệu ghim đứng đầu + in đậm cả dòng.
/// - "Cần chuẩn bị (bán thành phẩm)" (số mẻ cần làm): mục nhỏ THU GỌN mặc định bên dưới.
class RequirementsView extends StatelessWidget {
  const RequirementsView({super.key, required this.result});

  final CalcResult result;

  @override
  Widget build(BuildContext context) {
    if (result.isEmpty && result.issues.isEmpty) {
      return const Text('Chưa có gì để tính.');
    }
    List<MaterialTotal> sorted(List<MaterialTotal> items) =>
        sortPinnedThenName(items, isPinned: (t) => t.ingredient.isPinned, nameOf: (t) => t.ingredient.name);
    final raw = sorted(result.raw);
    final packaging = sorted(result.packaging);
    final materials = [...raw, ...packaging];
    final semis = sortPinnedThenName(
      result.semis,
      isPinned: (t) => t.ingredient.isPinned,
      nameOf: (t) => t.ingredient.name,
    );
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final issue in result.issues) _IssueBox(issue.message),
        if (materials.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: StripedTable(
              columns: [
                StripedColumn(raw.isNotEmpty ? 'Nguyên liệu' : 'Vật tư', flex: 2),
                const StripedColumn('Cần', numeric: true, flex: 3),
              ],
              rows: [
                for (final t in materials) [t.ingredient.name, formatMaterialTotal(t)],
              ],
              cellStyle: (_, col) => col == 1 ? const TextStyle(fontWeight: FontWeight.w600) : null,
              boldRows: {
                for (var i = 0; i < materials.length; i++)
                  if (materials[i].ingredient.isPinned) i,
              },
              sectionBefore: raw.isNotEmpty && packaging.isNotEmpty ? {raw.length: 'Vật tư'} : const {},
            ),
          ),
        if (semis.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                'Cần chuẩn bị (bán thành phẩm) – ${semis.length}',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              children: [
                StripedTable(
                  columns: const [
                    StripedColumn('Bán thành phẩm', flex: 2),
                    StripedColumn('Cần làm', numeric: true, flex: 3),
                  ],
                  rows: [
                    for (final t in semis) [t.ingredient.name, formatSemiTotal(t)],
                  ],
                  cellStyle: (_, col) => col == 1 ? const TextStyle(fontWeight: FontWeight.w600) : null,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _IssueBox extends StatelessWidget {
  const _IssueBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 20, color: Colors.orange.shade900),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: Colors.orange.shade900)),
          ),
        ],
      ),
    );
  }
}
