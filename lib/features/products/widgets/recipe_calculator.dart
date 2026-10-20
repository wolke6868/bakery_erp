import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/calc/recipe_calc.dart';
import '../../../core/widgets/requirements_view.dart';

/// Khung "Thử tính": nhập số bánh / số mẻ → tổng theo 3 nhóm Nguyên liệu / Vật tư /
/// Bán thành phẩm cần làm (dùng bộ tính lib/core/calc).
class RecipeCalculator extends StatefulWidget {
  const RecipeCalculator({
    super.key,
    required this.unitLabel,
    required this.compute,
    this.defaultCount = 10,
  });

  /// "bánh" / "mẻ".
  final String unitLabel;
  final CalcResult Function(int count) compute;
  final int defaultCount;

  @override
  State<RecipeCalculator> createState() => _RecipeCalculatorState();
}

class _RecipeCalculatorState extends State<RecipeCalculator> {
  late final _count = TextEditingController(text: '${widget.defaultCount}');

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = int.tryParse(_count.text) ?? 0;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.calculate_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text('Thử tính', style: theme.textTheme.titleMedium)),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _count,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(5),
                    ],
                    decoration: InputDecoration(suffixText: widget.unitLabel, isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (count <= 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Nhập số ${widget.unitLabel} lớn hơn 0.'),
              )
            else
              RequirementsView(result: widget.compute(count)),
          ],
        ),
      ),
    );
  }
}
