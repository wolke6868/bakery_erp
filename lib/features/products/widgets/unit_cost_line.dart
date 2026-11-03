import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/calc/profit_calc.dart';
import '../../../core/utils/vn_number.dart';
import '../../batches/data/profit_repository.dart';

/// Dòng "Giá vốn ước tính ≈ X đ/bánh · lãi gộp Y đ (Z%)" ở chi tiết Bánh / Topping (bước 5.3), theo
/// đơn giá lần mua GẦN NHẤT của cửa hàng. Nguyên liệu chưa có giá → ghi rõ "thiếu giá N nguyên liệu".
/// Truyền đúng 1 trong [productId] / [toppingId]. Dữ liệu NGHE 1 LẦN trong State.
class UnitCostLine extends StatefulWidget {
  const UnitCostLine({super.key, required this.storeId, required this.price, this.productId, this.toppingId});

  final String storeId;

  /// Giá bán 1 bánh / giá cộng thêm 1 phần topping.
  final int price;
  final String? productId;
  final String? toppingId;

  @override
  State<UnitCostLine> createState() => _UnitCostLineState();
}

class _UnitCostLineState extends State<UnitCostLine> {
  StreamSubscription<CostBasis>? _sub;
  CostBasis? _basis;

  @override
  void initState() {
    super.initState();
    _sub = const ProfitRepository().watchCostBasis(widget.storeId).listen((b) {
      if (mounted) setState(() => _basis = b);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final basis = _basis;
    if (basis == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isTopping = widget.toppingId != null;
    final unit = isTopping ? 'phần' : 'bánh';
    final hasRecipe = isTopping
        ? (basis.calc.toppingRecipes[widget.toppingId] ?? const []).isNotEmpty
        : (basis.calc.productRecipes[widget.productId] ?? const []).isNotEmpty;

    final String text;
    var warn = false;
    if (!hasRecipe) {
      text = isTopping
          ? 'Topping chỉ cộng tiền (không có công thức) – vốn nguyên liệu 0 đ.'
          : 'Chưa có công thức – chưa ước tính được giá vốn.';
      warn = !isTopping;
    } else {
      final e = estimateUnitCost(basis.calc, basis.prices, productId: widget.productId, toppingId: widget.toppingId);
      final cost = e.cost.round();
      final gross = widget.price - cost;
      final percent = widget.price > 0 ? ' (${formatVnNumber(gross * 100 / widget.price, maxDecimals: 1)}%)' : '';
      text =
          'Giá vốn ước tính ≈ ${formatVnd(cost)}/$unit · lãi gộp ${formatVnd(gross)}$percent'
          '${e.missing.isEmpty ? '' : ' – thiếu giá ${e.missing.length} nguyên liệu (${e.missing.map((i) => i.name).join(', ')})'}';
      warn = e.missing.isNotEmpty;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.calculate_outlined, size: 20, color: warn ? Colors.brown.shade700 : theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(fontWeight: FontWeight.w600, color: warn ? Colors.brown.shade900 : null),
                ),
                if (hasRecipe)
                  Text(
                    'Theo đơn giá lần mua gần nhất (nguyên liệu + vật tư).',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
