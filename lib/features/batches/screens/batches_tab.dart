import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/batch_calc.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/collapsible_section.dart';
import '../../stores/data/store_session.dart';
import '../data/batch_repository.dart';
import '../data/profit_repository.dart';
import '../models/batch.dart';
import '../widgets/batch_chips.dart';
import '../widgets/profit_section.dart';

/// Tab Đợt bánh: danh sách đợt nhóm theo trạng thái
/// (Lên đơn → Nấu bánh → Đang giao → Hoàn thành; nhóm Hoàn thành thu gọn mặc định).
class BatchesTab extends StatefulWidget {
  const BatchesTab({super.key, required this.session});

  final StoreSession session;

  @override
  State<BatchesTab> createState() => _BatchesTabState();
}

class _BatchesTabState extends State<BatchesTab> {
  static const _repo = BatchRepository();

  String? _storeId;
  Stream<List<BatchWithOrders>>? _stream;
  bool _showCompleted = false;
  StreamSubscription<Map<String, int>>? _profitSub;
  Map<String, int> _profits = const {};

  @override
  void dispose() {
    _profitSub?.cancel();
    super.dispose();
  }

  Stream<List<BatchWithOrders>> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchAll(storeId);
      // Lời / lỗ các đợt Hoàn thành (bước 5.3) – NGHE 1 LẦN trong State, nghe lại khi đổi cửa hàng.
      _profitSub?.cancel();
      _profits = const {};
      _profitSub = const ProfitRepository().watchCompletedProfits(storeId).listen((p) {
        if (mounted) setState(() => _profits = p);
      });
    }
    return _stream!;
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    if (store == null) return const SizedBox.shrink();
    return Scaffold(
      body: StreamBuilder(
        stream: _streamFor(store.storeId),
        builder: (context, snapshot) {
          final batches = snapshot.data;
          if (batches == null) return const Center(child: CircularProgressIndicator());
          if (batches.isEmpty) {
            return const CatalogEmptyState(
              icon: Icons.bakery_dining_outlined,
              message: 'Chưa có đợt bánh nào.\nBấm nút + để tạo đợt, rồi gom đơn vào đợt.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            children: [
              // Danh sách phiếu đi chợ (bước 5.1).
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/purchases'),
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('Phiếu đi chợ'),
                  ),
                ),
              ),
              for (final status in BatchStatus.values) ..._group(context, status, batches),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Tạo đợt',
        onPressed: () => context.push('/batches/new'),
        child: const Icon(Icons.add),
      ),
    );
  }

  List<Widget> _group(BuildContext context, BatchStatus status, List<BatchWithOrders> all) {
    final items = all.where((b) => b.batch.status == status).toList();
    if (items.isEmpty) return const [];
    final collapsible = status == BatchStatus.completed;
    final expanded = !collapsible || _showCompleted;
    final theme = Theme.of(context);
    return [
      if (collapsible)
        // Nhóm Hoàn thành: nút khung thu gọn dùng chung (thu gọn mặc định).
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
          child: CollapsibleHeader(
            icon: Icons.inventory_2_outlined,
            title: status.label,
            count: items.length,
            expanded: expanded,
            onTap: () => setState(() => _showCompleted = !_showCompleted),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(
            '${status.label} (${items.length})',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      if (expanded)
        for (final b in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _BatchCard(data: b, profit: _profits[b.batch.id]),
          ),
    ];
  }
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({required this.data, this.profit});

  final BatchWithOrders data;

  /// Lời / lỗ (chỉ đợt Hoàn thành; null = chưa tính xong).
  final int? profit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final batch = data.batch;
    final s = data.summary;
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      margin: EdgeInsets.zero,
      color: batch.color.header, // màu đợt
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/batches/${batch.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      batch.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  BatchStatusChip(batch.status),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.event, size: 16, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Expanded(child: Text(batch.expectedText ?? 'Chưa có ngày giao dự kiến', style: muted)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: Text('${s.validOrders} đơn · ${s.totalItems} bánh', style: muted)),
                  Text(formatVnd(s.revenue), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
              if (batch.status == BatchStatus.completed && profit != null) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    profitLabel(profit!),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: profitColor(profit!),
                    ),
                  ),
                ),
              ],
              if (s.lateOrders > 0) ...[
                const SizedBox(height: 6),
                LateAdditionChip(label: '${s.lateOrders} đơn đặt thêm'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
