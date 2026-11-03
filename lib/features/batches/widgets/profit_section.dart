import 'package:flutter/material.dart';

import '../../../core/calc/profit_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/collapsible_section.dart';
import '../../../core/widgets/striped_table.dart';

/// Số tiền trong bảng (không kèm " đ" cho gọn; tiêu đề cột ghi đơn vị).
String _m(int v) => formatVnNumber(v, maxDecimals: 0);

/// Lượng theo đơn vị mua (nếu có hệ số) – ví dụ "60 kg"; không thì đơn vị gốc.
String _qty(CalcIngredient ing, double base) {
  final f = ing.purchaseFactor;
  if (f != null && f > 0 && ing.purchaseUnit != null) {
    return '${formatVnNumber(base / f, maxDecimals: 2)} ${ing.purchaseUnit}';
  }
  return '${formatVnNumber(base, maxDecimals: 2)} ${ing.baseUnit}';
}

/// Đơn giá theo đơn vị mua (nếu có) – ví dụ "16.667 đ/kg".
String _unitPrice(CalcIngredient ing, double perBase) {
  final f = ing.purchaseFactor;
  if (f != null && f > 0 && ing.purchaseUnit != null) return '${formatVnd((perBase * f).round())}/${ing.purchaseUnit}';
  return '${formatVnNumber(perBase, maxDecimals: 2)} đ/${ing.baseUnit}';
}

String _day(DateTime utc) {
  final d = vnNow(utc);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

/// "Lời 11.590.000 đ" / "Lỗ 200.000 đ".
String profitLabel(int profit) => profit >= 0 ? 'Lời ${formatVnd(profit)}' : 'Lỗ ${formatVnd(-profit)}';

Color profitColor(int profit) => profit >= 0 ? Colors.green.shade800 : Colors.red.shade800;

/// Mục thu gọn "Lời / lỗ" của chi tiết đợt (bước 5.3). Đợt Hoàn thành: mở sẵn ([completed]); chưa
/// Hoàn thành: nhãn "Tạm tính". Dữ liệu [profit] do màn cha nghe 1 lần trong State.
class ProfitSection extends StatelessWidget {
  const ProfitSection({super.key, required this.profit, required this.completed});

  final BatchProfit? profit;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = profit;
    return CollapsibleSection(
      icon: Icons.savings_outlined,
      title: p == null ? '💰 Lời / lỗ' : '💰 Lời / lỗ · ${profitLabel(p.total.profit)}',
      initiallyExpanded: completed,
      children: p == null ? const [LinearProgressIndicator()] : _content(context, p),
    );
  }

  List<Widget> _content(BuildContext context, BatchProfit p) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final t = p.total;
    final cols = p.hasLate ? [p.main, p.late, t] : [t];
    final profitRow = 3;
    return [
      if (!completed)
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'Tạm tính – đợt chưa Hoàn thành',
              style: TextStyle(color: Colors.brown.shade900, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ..._warnings(context, p),
      const SizedBox(height: 8),
      StripedTable(
        columns: [
          const StripedColumn('(đ)', flex: 4),
          if (p.hasLate) ...[
            const StripedColumn('Đơn chính', numeric: true, flex: 4),
            StripedColumn('Đặt thêm', numeric: true, flex: 4, headerColor: Colors.deepOrange.shade800),
          ],
          const StripedColumn('Tổng', numeric: true, flex: 4),
        ],
        rows: [
          ['Doanh thu', for (final c in cols) _m(c.revenue)],
          ['Tiền đi chợ', for (final c in cols) _m(c.shopping)],
          ['Chi phí khác', for (final c in cols) _m(c.expenses)],
          ['Lời / lỗ', for (final c in cols) _m(c.profit)],
        ],
        boldRows: {profitRow},
        cellStyle: (r, c) => r == profitRow && c > 0 ? TextStyle(color: profitColor(cols[c - 1].profit)) : null,
      ),
      const SizedBox(height: 8),
      _line(context, 'Đã thu', formatVnd(p.paid), color: Colors.green.shade800),
      _line(context, 'Còn phải thu', formatVnd(p.due), bold: true, color: p.due > 0 ? theme.colorScheme.error : null),
      const SizedBox(height: 8),
      // ---- Hao hụt / dư ----
      _line(context, 'Giá vốn theo công thức', formatVnd(p.recipeCost)),
      _line(context, 'Hao hụt / dư', '${p.waste > 0 ? '+' : ''}${formatVnd(p.waste)}', bold: true),
      Text(
        '= Tiền đi chợ − giá vốn theo công thức. Dương = mua dư, âm = mua thiếu so với công thức'
        '${p.recipeCostComplete ? '' : ' (có nguyên liệu chưa có giá – số này chưa chính xác)'}.',
        style: muted,
      ),
      CollapsibleSection(
        key: const ValueKey('profit_waste'),
        icon: Icons.scale_outlined,
        title: 'Hao hụt từng nguyên liệu',
        count: p.ingredients.length,
        children: [_wasteTable(context, p)],
      ),
      CollapsibleSection(
        key: const ValueKey('profit_unit_cost'),
        icon: Icons.bakery_dining_outlined,
        title: 'Giá vốn mỗi bánh',
        count: p.products.length + p.toppings.length,
        children: _unitCostTables(context, p),
      ),
    ];
  }

  Widget _line(BuildContext context, String label, String value, {bool bold = false, Color? color}) {
    final style = TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Text(value, style: style),
        ],
      ),
    );
  }

  List<Widget> _warnings(BuildContext context, BatchProfit p) {
    final lines = <String>[
      if (p.missingPrice.isNotEmpty)
        'Chưa có giá (chưa từng mua): ${p.missingPrice.map((i) => i.name).join(', ')} – giá vốn CHƯA tính các món này.',
      for (final r in p.temporaryPrice)
        '${r.ingredient.name}: chưa mua cho đợt này – giá tạm từ phiếu ngày ${_day(r.price!.date!)} '
            '(${_unitPrice(r.ingredient, r.price!.perBase)}).',
      if (p.productsWithoutRecipe.isNotEmpty)
        'Bánh chưa có công thức: ${p.productsWithoutRecipe.join(', ')} – chưa tính được giá vốn.',
      for (final i in p.issues) i.message,
    ];
    if (lines.isEmpty) return const [];
    return [
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('⚠ $l', style: TextStyle(color: Colors.brown.shade900)),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _wasteTable(BuildContext context, BatchProfit p) {
    final rows = sortPinnedThenName(
      p.ingredients,
      isPinned: (r) => r.ingredient.isPinned,
      nameOf: (r) => r.ingredient.name,
    );
    if (rows.isEmpty) return Text('Chưa có nguyên liệu nào.', style: TextStyle(color: Theme.of(context).hintColor));
    String priceText(IngredientCost r) => switch (r.price) {
      null => 'chưa có giá',
      final price => '${_unitPrice(r.ingredient, price.perBase)}${r.source == PriceSource.latest ? ' (giá tạm)' : ''}',
    };
    return StripedTable(
      columns: const [
        StripedColumn('Nguyên liệu · đơn giá', flex: 4),
        StripedColumn('Cần', numeric: true, flex: 2),
        StripedColumn('Đã mua', numeric: true, flex: 2),
        StripedColumn('Chênh (đ)', numeric: true, flex: 3),
      ],
      rows: [
        for (final r in rows)
          [
            '${r.ingredient.isPinned ? '📌 ' : ''}${r.ingredient.name}\n${priceText(r)}',
            _qty(r.ingredient, r.neededBase),
            _qty(r.ingredient, r.boughtBase),
            r.diff == null ? '?' : '${r.diff! > 0 ? '+' : ''}${_m(r.diff!)}',
          ],
      ],
      boldRows: {
        for (var i = 0; i < rows.length; i++)
          if (rows[i].ingredient.isPinned) i,
      },
    );
  }

  List<Widget> _unitCostTables(BuildContext context, BatchProfit p) {
    String costText(UnitCostRow r) {
      if (!r.hasRecipe) return 'Chưa có CT';
      return '${_m(r.cost.cost.round())}${r.cost.complete ? '' : ' *'}';
    }

    final anyIncomplete = [...p.products, ...p.toppings].any((r) => r.hasRecipe && !r.cost.complete);
    return [
      if (p.products.isEmpty)
        Text('Chưa có bánh nào trong đợt.', style: TextStyle(color: Theme.of(context).hintColor))
      else
        StripedTable(
          columns: const [
            StripedColumn('Bánh', flex: 3),
            StripedColumn('Giá bán', numeric: true, flex: 2),
            StripedColumn('Vốn NL', numeric: true, flex: 2),
            StripedColumn('Lãi gộp (%)', numeric: true, flex: 3),
          ],
          rows: [
            for (final r in p.products)
              [
                r.name,
                _m(r.price),
                costText(r),
                r.hasRecipe
                    ? '${_m(r.grossProfit)}\n${r.marginPercent == null ? '–' : '${formatVnNumber(r.marginPercent!, maxDecimals: 1)}%'}'
                    : '?',
              ],
          ],
        ),
      if (p.toppings.isNotEmpty) ...[
        const SizedBox(height: 8),
        StripedTable(
          columns: const [
            StripedColumn('Topping', flex: 3),
            StripedColumn('Giá cộng thêm', numeric: true, flex: 3),
            StripedColumn('Vốn NL/phần', numeric: true, flex: 3),
          ],
          rows: [
            for (final r in p.toppings) [r.name, _m(r.price), r.hasRecipe ? costText(r) : '0 (chỉ cộng tiền)'],
          ],
        ),
      ],
      if (anyIncomplete)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '* thiếu giá một số nguyên liệu – vốn thực tế cao hơn số này.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'Vốn NL = nguyên liệu + vật tư theo công thức × đơn giá thực tế của đợt (chưa tính chi phí khác).',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    ];
  }
}
