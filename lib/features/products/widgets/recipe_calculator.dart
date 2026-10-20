import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/product.dart';

/// Khung "Thử tính": nhập số bánh → tổng từng nguyên liệu theo đơn vị gốc,
/// kèm quy ra đơn vị mua ("2.550 g ≈ 2,55 kg").
class RecipeCalculator extends StatefulWidget {
  const RecipeCalculator({super.key, required this.lines});

  final List<RecipeLine> lines;

  @override
  State<RecipeCalculator> createState() => _RecipeCalculatorState();
}

class _RecipeCalculatorState extends State<RecipeCalculator> {
  final _count = TextEditingController(text: '10');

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
                    decoration: const InputDecoration(
                      suffixText: 'bánh',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (widget.lines.isEmpty)
              const Text('Thêm nguyên liệu vào công thức để thử tính.')
            else if (count <= 0)
              const Text('Nhập số bánh lớn hơn 0.')
            else
              for (final line in widget.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: Text(line.ingredientName)),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: Text(
                          line.totalFor(count),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
