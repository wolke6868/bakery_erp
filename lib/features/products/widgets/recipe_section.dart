import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/calc_format.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/data/calc_data_repository.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_list.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../../ingredients/models/ingredient.dart';
import '../models/product.dart';
import 'recipe_calculator.dart';
import 'recipe_editor.dart';
import 'recipe_quantity_dialog.dart';

/// Mục công thức dùng chung (bánh: "cho 1 bánh"; bán thành phẩm: "cho 1 mẻ"):
/// danh sách dòng (bấm để sửa / xóa), Thêm nguyên liệu (bảng chọn nhóm theo loại),
/// Sao chép (nếu có), khung Thử tính (bộ tính lib/core/calc).
class RecipeSection extends StatefulWidget {
  const RecipeSection({super.key, required this.editor});

  final RecipeEditor editor;

  @override
  State<RecipeSection> createState() => _RecipeSectionState();
}

class _RecipeSectionState extends State<RecipeSection> {
  late final Stream<List<RecipeLine>> _lines = widget.editor.watchLines();
  late final Stream<CalcData> _calcData = watchCalcData(widget.editor.storeId);

  RecipeEditor get _editor => widget.editor;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _calcData,
      builder: (context, dataSnapshot) => StreamBuilder(
        stream: _lines,
        builder: (context, snapshot) {
          final lines = snapshot.data;
          if (lines == null) return const Center(child: CircularProgressIndicator());
          lines.sort((a, b) => compareVietnamese(a.ingredientName, b.ingredientName));
          return _buildContent(context, lines, dataSnapshot.data);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<RecipeLine> lines, CalcData? data) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_editor.intro, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _editor.emptyRecipeText == null
                ? const Align(alignment: Alignment.centerLeft, child: WarningChip('Chưa có công thức'))
                : Text(
                    _editor.emptyRecipeText!,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
                  ),
          ),
        for (final line in lines) _LineTile(line: line, data: data, onTap: () => _editLine(line)),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _addIngredient(lines),
            icon: const Icon(Icons.add),
            label: const Text('Thêm nguyên liệu'),
          ),
        ),
        if (_editor.copyLabel case final label?) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _editor.copyFromOther(context, lines),
              icon: const Icon(Icons.copy_all),
              label: Text(label),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (data != null)
          RecipeCalculator(
            unitLabel: _editor.calcUnit,
            defaultCount: _editor.calcUnit == 'mẻ' ? 1 : 10,
            compute: (count) => _editor.calculate(data, count),
          ),
      ],
    );
  }

  Future<void> _editLine(RecipeLine line) async {
    final result = await showRecipeQuantityDialog(
      context,
      ingredientName: line.ingredientName,
      baseUnit: line.baseUnit,
      initial: line.quantity,
      perLabel: _editor.perLabel,
    );
    if (result == null) return;
    if (result.delete) {
      await _editor.deleteLine(line.id);
    } else {
      await _editor.updateQuantity(line.id, result.quantity!);
    }
  }

  Future<void> _addIngredient(List<RecipeLine> lines) async {
    final rows = await appDb.getAll(
      'SELECT * FROM ingredients WHERE store_id = ? AND is_active = 1',
      [_editor.storeId],
    );
    final ingredients = rows
        .map(Ingredient.fromRow)
        .where((i) => _editor.pickableKinds.contains(i.kind) && i.id != _editor.selfIngredientId)
        .toList();
    final inRecipe = {for (final l in lines) l.ingredientId};
    if (!mounted) return;

    final picked = await showPickerSheet<Ingredient>(
      context,
      title: 'Chọn nguyên liệu',
      items: ingredients,
      nameOf: (i) => i.name,
      subtitleOf: (i) => 'dùng theo ${i.baseUnit}',
      trailingOf: (i) => inRecipe.contains(i.id) ? const Text('Đã có') : null,
      groupOf: (i) => i.kind.label,
      groupOrder: [for (final k in IngredientKind.values) k.label],
      searchHint: 'Tìm nguyên liệu (không cần dấu)',
      emptyText: 'Không tìm thấy nguyên liệu đang dùng.',
      createLabel: 'Tạo nguyên liệu mới',
    );
    if (picked == null || !mounted) return;

    Ingredient? ingredient = picked.item;
    if (picked.createName != null) {
      // Tạo nguyên liệu mới, xong quay lại và chọn sẵn nguyên liệu vừa tạo.
      final newId = await context.push<String>('/settings/ingredients/new', extra: picked.createName);
      if (newId == null) return;
      final row = await appDb.getOptional('SELECT * FROM ingredients WHERE id = ?', [newId]);
      if (row == null) return;
      ingredient = Ingredient.fromRow(row);
      if (!_editor.pickableKinds.contains(ingredient.kind) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${ingredient.name}" là ${ingredient.kind.label.toLowerCase()}, '
              'không dùng được trong công thức này.')),
        );
        return;
      }
    }
    if (ingredient == null || !mounted) return;

    // Đã có trong công thức → mở dòng đó để sửa thay vì thêm trùng.
    final existing = lines.where((l) => l.ingredientId == ingredient!.id).firstOrNull;
    if (existing != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${ingredient.name}" đã có trong công thức – sửa số lượng.')),
      );
      await _editLine(existing);
      return;
    }

    final result = await showRecipeQuantityDialog(
      context,
      ingredientName: ingredient.name,
      baseUnit: ingredient.baseUnit,
      perLabel: _editor.perLabel,
    );
    if (result?.quantity == null) return;
    // Kiểm tra lại lần cuối (máy khác có thể vừa thêm).
    final lineId = await _editor.findLine(ingredient.id);
    if (lineId != null) {
      await _editor.updateQuantity(lineId, result!.quantity!);
    } else {
      await _editor.addLine(ingredient.id, result!.quantity!);
    }
  }
}

/// Một dòng công thức: tên + nhãn loại (Vật tư / Bán thành phẩm) + số lượng.
/// Bán thành phẩm có dòng phụ "= 500 g Nếp + 200 ml Nước cốt dừa + 5 g Muối".
class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.data, required this.onTap});

  final RecipeLine line;
  final CalcData? data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSemi = line.kind == IngredientKind.semi;
    final expansion = isSemi && data != null
        ? formatExpansion(expandSemi(data!, line.ingredientId, line.quantity))
        : '';
    final badges = [
      if (line.kind != IngredientKind.raw) KindChip(line.kind),
      if (!line.ingredientActive) const WarningChip('Đã ngừng dùng'),
      if (isSemi && data != null && expansion.isEmpty)
        const WarningChip('Bán thành phẩm chưa có công thức'),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(line.ingredientName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: (badges.isEmpty && expansion.isEmpty)
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (badges.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(spacing: 6, runSpacing: 4, children: badges),
                    ),
                  if (expansion.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(expansion, style: theme.textTheme.bodySmall),
                    ),
                ],
              ),
        trailing: Text(
          '${formatVnNumber(line.quantity)} ${line.baseUnit}',
          style: theme.textTheme.titleMedium,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// Nhãn loại nguyên liệu, dùng chung cho danh sách và công thức.
class KindChip extends StatelessWidget {
  const KindChip(this.kind, {super.key});

  final IngredientKind kind;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (kind) {
      IngredientKind.raw => (Colors.brown.shade50, Colors.brown.shade800),
      IngredientKind.packaging => (Colors.blueGrey.shade50, Colors.blueGrey.shade800),
      IngredientKind.semi => (Colors.purple.shade50, Colors.purple.shade800),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(kind.label, style: TextStyle(fontSize: 12, color: fg)),
    );
  }
}
