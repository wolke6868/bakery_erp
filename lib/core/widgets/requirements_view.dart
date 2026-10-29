import 'package:flutter/material.dart';

import '../calc/calc_format.dart';
import '../calc/recipe_calc.dart';
import 'striped_table.dart';

/// Hiện kết quả bộ tính theo 3 nhóm: Nguyên liệu / Vật tư / Bán thành phẩm cần làm,
/// kèm cảnh báo thiếu dữ liệu (màu cam). Mỗi nhóm là 1 bảng sọc dùng chung (StripedTable).
/// Dùng cho Thử tính (Bánh / Topping / Bán thành phẩm), Nguyên liệu dự kiến của Đợt, sau này Cần mua.
class RequirementsView extends StatelessWidget {
  const RequirementsView({super.key, required this.result});

  final CalcResult result;

  @override
  Widget build(BuildContext context) {
    if (result.isEmpty && result.issues.isEmpty) {
      return const Text('Chưa có gì để tính.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final issue in result.issues) _IssueBox(issue.message),
        if (result.raw.isNotEmpty)
          _Group(
            title: 'Nguyên liệu',
            rows: [for (final t in result.raw) (t.ingredient.name, formatMaterialTotal(t))],
          ),
        if (result.packaging.isNotEmpty)
          _Group(
            title: 'Vật tư',
            rows: [for (final t in result.packaging) (t.ingredient.name, formatMaterialTotal(t))],
          ),
        if (result.semis.isNotEmpty)
          _Group(
            title: 'Bán thành phẩm cần làm',
            rows: [for (final t in result.semis) (t.ingredient.name, formatSemiTotal(t))],
          ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: StripedTable(
        columns: [StripedColumn(title, flex: 2), const StripedColumn('Cần', numeric: true, flex: 3)],
        rows: [
          for (final (name, value) in rows) [name, value],
        ],
        cellStyle: (_, col) => col == 1 ? const TextStyle(fontWeight: FontWeight.w600) : null,
      ),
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
          Expanded(child: Text(message, style: TextStyle(color: Colors.orange.shade900))),
        ],
      ),
    );
  }
}
