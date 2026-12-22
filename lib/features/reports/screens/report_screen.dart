import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/report_calc.dart';
import '../../../core/share/summary_texts.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/collapsible_section.dart';
import '../../../core/widgets/share_preview_sheet.dart';
import '../../../core/widgets/striped_table.dart';
import '../../../core/widgets/warning_box.dart';
import '../../batches/data/profit_repository.dart';
import '../../batches/widgets/batch_chips.dart';
import '../../batches/widgets/profit_section.dart' show profitColor, profitLabel;
import '../../purchases/widgets/batch_pick_sheet.dart' show BatchColorChip;
import '../../stores/data/store_session.dart';

/// Báo cáo tháng (bước 6.1) – Menu & Cài đặt → Báo cáo. Doanh thu và lời / lỗ tính THEO ĐỢT
/// (report_calc + profit_calc). Mở toàn màn hình (route /settings/reports).
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.session});

  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final storeId = session.current?.storeId;
        return Scaffold(
          appBar: AppBar(title: const Text('Báo cáo tháng')),
          body: storeId == null ? const SizedBox.shrink() : ReportView(key: ValueKey(storeId), storeId: storeId),
        );
      },
    );
  }
}

/// Thân màn báo cáo của 1 cửa hàng. Dữ liệu NGHE 1 LẦN trong State. [nowUtc]: chỉ truyền khi test.
class ReportView extends StatefulWidget {
  const ReportView({super.key, required this.storeId, this.nowUtc});

  final String storeId;
  final DateTime? nowUtc;

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  StreamSubscription<ReportData>? _sub;
  ReportData? _data;
  late final ReportMonth _current = ReportMonth.current(widget.nowUtc);
  late ReportMonth _month = _current;

  @override
  void initState() {
    super.initState();
    _sub = const ProfitRepository().watchReport(widget.storeId).listen((d) {
      if (mounted) setState(() => _data = d);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _pickMonth() async {
    final picked = await showDialog<ReportMonth>(
      context: context,
      builder: (context) => _MonthPickerDialog(initial: _month),
    );
    if (picked != null) setState(() => _month = picked);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final report = buildMonthReport(_month, data.items);
    final previous = buildMonthReport(_month.previous, data.items);
    final undated = undatedBatches(data.items);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _monthBar(context),
                const SizedBox(height: 8),
                _SummaryCard(report: report, previous: previous),
                // Gửi báo cáo tháng vào nhóm Zalo nội bộ (bước 6.2).
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => showSharePreviewSheet<Never>(
                        context,
                        title: 'Gửi báo cáo tháng',
                        buildText: (_) =>
                            monthReportText(report, previous, nowUtc: widget.nowUtc ?? DateTime.now().toUtc()),
                      ),
                      icon: const Icon(Icons.summarize_outlined),
                      label: const Text('Gửi báo cáo tháng'),
                    ),
                  ),
                ),
                if (report.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Không có đợt nào trong ${_month.label}.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  )
                else
                  ..._details(context, data, report),
                CollapsibleSection(
                  key: const ValueKey('report_12_months'),
                  icon: Icons.calendar_month_outlined,
                  title: '12 tháng gần nhất',
                  children: [_recentTable(context, data)],
                ),
                if (undated.isNotEmpty) ..._undated(context, data, undated),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthBar(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton.outlined(
          tooltip: 'Tháng trước',
          onPressed: () => setState(() => _month = _month.previous),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton(
            onPressed: _pickMonth,
            child: Text(
              _month.label,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        IconButton.outlined(
          tooltip: 'Tháng sau',
          onPressed: () => setState(() => _month = _month.next),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  List<Widget> _details(BuildContext context, ReportData data, MonthReport r) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return [
      // ---- Cảnh báo gộp ----
      if (r.missingPrice.isNotEmpty || r.temporaryPrice.isNotEmpty)
        WarningBox([
          if (r.missingPrice.isNotEmpty)
            'Chưa có giá (chưa từng mua): ${r.missingPrice.join(', ')} – giá vốn chưa tính các món này.',
          if (r.temporaryPrice.isNotEmpty) 'Dùng giá tạm (chưa mua cho đợt): ${r.temporaryPrice.join(', ')}.',
        ]),

      // ---- Các đợt trong tháng ----
      SectionTitle('Các đợt trong tháng (${r.batches.length})'),
      _TapTable(
        columns: const ['Đợt', 'Doanh thu', 'Lời / lỗ'],
        flex: const [5, 4, 4],
        rows: [
          for (final b in r.batches)
            _TapRow(
              onTap: () => context.push('/batches/${b.id}'),
              cells: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (data.batches[b.id] case final batch?) BatchColorChip(batch) else Text(b.name),
                    const SizedBox(height: 4),
                    if (data.batches[b.id] case final batch?) BatchStatusChip(batch.status),
                  ],
                ),
                Text(formatVnNumber(b.profit.total.revenue), textAlign: TextAlign.right),
                Text(
                  formatVnNumber(b.profit.total.profit),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontWeight: FontWeight.w800, color: profitColor(b.profit.total.profit)),
                ),
              ],
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Đơn vị: đ. Bấm 1 đợt để mở chi tiết.', style: muted),
      ),

      // ---- Bánh bán chạy ----
      const SectionTitle('Bánh bán chạy'),
      StripedTable(
        columns: const [
          StripedColumn('Bánh', flex: 5),
          StripedColumn('Số bánh', numeric: true, flex: 3),
          StripedColumn('Doanh thu (đ)', numeric: true, flex: 4),
        ],
        rows: [
          for (final p in r.products) [p.name, formatVnNumber(p.count), formatVnNumber(p.revenue)],
        ],
      ),
      if (r.toppings.isNotEmpty) ...[
        const SizedBox(height: 8),
        StripedTable(
          columns: const [
            StripedColumn('Topping', flex: 5),
            StripedColumn('Số phần', numeric: true, flex: 3),
            StripedColumn('Doanh thu (đ)', numeric: true, flex: 4),
          ],
          rows: [
            for (final p in r.toppings) [p.name, formatVnNumber(p.count), formatVnNumber(p.revenue)],
          ],
        ),
      ],
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Chỉ tính đơn hợp lệ. Doanh thu bánh không kể topping.', style: muted),
      ),

      // ---- Chi phí ----
      const SectionTitle('Chi phí'),
      StripedTable(
        columns: const [StripedColumn('Khoản', flex: 6), StripedColumn('Số tiền (đ)', numeric: true, flex: 5)],
        rows: [
          ['Tiền đi chợ', formatVnNumber(r.shopping)],
          ['Chi phí khác', formatVnNumber(r.expenses)],
          ['Giá vốn theo công thức', formatVnNumber(r.recipeCost)],
          ['Hao hụt / dư', '${r.waste > 0 ? '+' : ''}${formatVnNumber(r.waste)}'],
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'Hao hụt / dư = Tiền đi chợ − giá vốn theo công thức (dương = mua dư).'
          '${r.recipeCostComplete ? '' : ' Có nguyên liệu chưa có giá – số này chưa chính xác.'}',
          style: muted,
        ),
      ),
    ];
  }

  Widget _recentTable(BuildContext context, ReportData data) {
    final last = _month.compareTo(_current) > 0 ? _month : _current;
    final months = recentMonths(last, data.items);
    return _TapTable(
      columns: const ['Tháng', 'Doanh thu', 'Lời / lỗ'],
      flex: const [4, 5, 5],
      rows: [
        for (final m in months)
          _TapRow(
            selected: m.month == _month,
            onTap: () => setState(() => _month = m.month),
            cells: [
              Text(
                m.month.shortLabel,
                style: TextStyle(fontWeight: m.month == _month ? FontWeight.w800 : FontWeight.w500),
              ),
              Text(m.batchCount == 0 ? '–' : formatVnNumber(m.revenue), textAlign: TextAlign.right),
              Text(
                m.batchCount == 0 ? '–' : formatVnNumber(m.profit),
                textAlign: TextAlign.right,
                style: TextStyle(fontWeight: FontWeight.w700, color: m.batchCount == 0 ? null : profitColor(m.profit)),
              ),
            ],
          ),
      ],
    );
  }

  List<Widget> _undated(BuildContext context, ReportData data, List<ReportBatch> undated) {
    final theme = Theme.of(context);
    return [
      SectionTitle('Chưa xác định tháng (${undated.length})'),
      Text(
        'Các đợt này chưa có ngày giao dự kiến và chưa Hoàn thành nên chưa vào báo cáo tháng nào. '
        'Hãy sửa đợt và đặt ngày giao dự kiến.',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 8),
      for (final b in undated)
        Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            minTileHeight: 56,
            title: Align(
              alignment: Alignment.centerLeft,
              child: switch (data.batches[b.id]) {
                final batch? => BatchColorChip(batch),
                null => Text(b.name),
              },
            ),
            subtitle: Text('Doanh thu ${formatVnd(b.profit.total.revenue)}'),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () => context.push('/batches/${b.id}/edit'),
          ),
        ),
    ];
  }
}

/// Thẻ tổng của tháng: doanh thu, lời / lỗ (chữ to), so với tháng trước, số đợt / đơn / bánh,
/// Đã thu / Còn phải thu, nhãn "Tạm tính".
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report, required this.previous});

  final MonthReport report;
  final MonthReport previous;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = report;
    final hasPrev = !previous.isEmpty;
    final revenueChange = changePercent(r.revenue, previous.revenue, hasPrevious: hasPrev);
    final profitChange = changePercent(r.profit, previous.profit, hasPrevious: hasPrev);
    final big = theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800);

    Widget change(double? p) {
      if (p == null || r.isEmpty) return const SizedBox.shrink();
      final up = p >= 0;
      return Text(
        '${up ? '▲' : '▼'} ${formatVnNumber(p.abs(), maxDecimals: 1)}% so với tháng trước',
        style: TextStyle(color: up ? Colors.green.shade800 : Colors.red.shade800, fontWeight: FontWeight.w600),
      );
    }

    Widget line(String label, String value, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(color: color, fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (r.pendingCount > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    'Tạm tính: ${r.pendingCount} đợt chưa hoàn thành',
                    style: TextStyle(color: Colors.brown.shade900, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            Text('Doanh thu', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            Text(formatVnd(r.revenue), style: big),
            change(revenueChange),
            const SizedBox(height: 12),
            Text('Lời / lỗ', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            Text(profitLabel(r.profit), style: big?.copyWith(color: r.isEmpty ? null : profitColor(r.profit))),
            change(profitChange),
            const Divider(height: 24),
            Text(
              '${r.batches.length} đợt · ${formatVnNumber(r.orderCount)} đơn hợp lệ · ${formatVnNumber(r.itemCount)} bánh',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            line('Đã thu', formatVnd(r.paid), color: Colors.green.shade800),
            line('Còn phải thu', formatVnd(r.due), color: r.due > 0 ? theme.colorScheme.error : null, bold: true),
          ],
        ),
      ),
    );
  }
}

class _TapRow {
  const _TapRow({required this.cells, required this.onTap, this.selected = false});
  final List<Widget> cells;
  final VoidCallback onTap;
  final bool selected;
}

/// Bảng sọc BẤM ĐƯỢC từng dòng (cùng kiểu StripedTable: tiêu đề đậm, dòng sọc 2 màu, kẻ ngang;
/// ô là widget để đặt chip màu đợt). Cột đầu căn trái, các cột sau căn phải.
class _TapTable extends StatelessWidget {
  const _TapTable({required this.columns, required this.flex, required this.rows});

  final List<String> columns;
  final List<int> flex;
  final List<_TapRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final line = BorderSide(color: colors.outlineVariant);
    Widget row(List<Widget> cells) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var c = 0; c < cells.length; c++)
          Expanded(
            flex: flex[c],
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: Align(alignment: c == 0 ? Alignment.centerLeft : Alignment.centerRight, child: cells[c]),
            ),
          ),
      ],
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: line, bottom: line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: colors.surfaceContainerHighest,
              child: row([
                for (var c = 0; c < columns.length; c++)
                  Text(
                    columns[c],
                    textAlign: c == 0 ? TextAlign.left : TextAlign.right,
                    style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
              ]),
            ),
            for (var r = 0; r < rows.length; r++)
              Material(
                color: rows[r].selected
                    ? colors.secondaryContainer
                    : (r.isOdd ? colors.surfaceContainerLow : colors.surface),
                child: InkWell(
                  onTap: rows[r].onTap,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(border: Border(top: line)),
                    child: row(rows[r].cells),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Chọn tháng / năm: ‹ năm › + lưới 12 tháng.
class _MonthPickerDialog extends StatefulWidget {
  const _MonthPickerDialog({required this.initial});

  final ReportMonth initial;

  @override
  State<_MonthPickerDialog> createState() => _MonthPickerDialogState();
}

class _MonthPickerDialogState extends State<_MonthPickerDialog> {
  late int _year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          IconButton(
            tooltip: 'Năm trước',
            onPressed: () => setState(() => _year--),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(child: Text('Năm $_year', textAlign: TextAlign.center)),
          IconButton(
            tooltip: 'Năm sau',
            onPressed: () => setState(() => _year++),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      content: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (var m = 1; m <= 12; m++)
            SizedBox(
              width: 72,
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: Text('Th $m', textAlign: TextAlign.center),
                ),
                showCheckmark: false,
                selected: widget.initial == ReportMonth(_year, m),
                onSelected: (_) => Navigator.of(context).pop(ReportMonth(_year, m)),
              ),
            ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Đóng'))],
    );
  }
}
