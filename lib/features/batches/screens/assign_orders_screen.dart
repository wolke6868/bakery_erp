import 'package:flutter/material.dart';

import '../../../core/calc/batch_calc.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../orders/models/order.dart';
import '../../orders/widgets/order_labels.dart';
import '../data/batch_repository.dart';
import '../models/batch.dart';

/// Mở màn "Gom đơn" cho [batch]. Trả về số đơn đã gán (null nếu đóng).
Future<int?> showAssignOrders(BuildContext context, Batch batch) =>
    Navigator.of(context)
        .push<int>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AssignOrdersScreen(batch: batch)));

/// Chọn nhiều đơn CHƯA GÁN ĐỢT (chỉ Mới / Chờ giao) để gom vào đợt.
class AssignOrdersScreen extends StatefulWidget {
  const AssignOrdersScreen({super.key, required this.batch});

  final Batch batch;

  @override
  State<AssignOrdersScreen> createState() => _AssignOrdersScreenState();
}

class _AssignOrdersScreenState extends State<AssignOrdersScreen> {
  static const _repo = BatchRepository();

  late final Future<List<Order>> _orders = _repo.loadUnassignedOrders(widget.batch.storeId);
  final _selected = <String>{};
  String _query = '';
  bool _saving = false;
  String? _error;

  Future<void> _assign() async {
    if (_selected.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final count = await _repo.assignOrders(widget.batch.id, _selected);
      if (mounted) Navigator.of(context).pop(count);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final late = widget.batch.status != BatchStatus.collecting;
    return Scaffold(
      appBar: AppBar(title: Text('Gom đơn vào "${widget.batch.name}"')),
      body: FutureBuilder(
        future: _orders,
        builder: (context, snapshot) {
          final all = snapshot.data;
          if (all == null) return const Center(child: CircularProgressIndicator());
          if (all.isEmpty) {
            return const CatalogEmptyState(
              icon: Icons.inbox_outlined,
              message: 'Không có đơn nào chưa gán đợt.\n(Chỉ gom được đơn Mới / Chờ giao.)',
            );
          }
          // Đơn của cùng 1 khách đứng cạnh nhau (chỉ sắp xếp hiển thị, không gộp đơn).
          final perCustomer = <String, int>{};
          for (final o in all) {
            perCustomer[o.customerId] = (perCustomer[o.customerId] ?? 0) + 1;
          }
          final shown = groupKeepingOrder(all, (o) => o.customerId)
              .expand((g) => g)
              .where((o) => matchesSearch(_query, texts: [o.customerName, o.code], phones: [o.customerPhone]))
              .toList();
          return Column(
            children: [
              if (late)
                Container(
                  width: double.infinity,
                  color: Colors.orange.shade50,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Đợt đang "${widget.batch.status.label}": đơn gom vào sẽ được đánh dấu Đơn đặt thêm.',
                    style: TextStyle(color: Colors.orange.shade900),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Tìm khách / SĐT / mã đơn (không cần dấu)',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _selected.addAll(shown.map((o) => o.id))),
                      child: const Text('Chọn hết'),
                    ),
                    TextButton(
                      onPressed: _selected.isEmpty ? null : () => setState(_selected.clear),
                      child: const Text('Bỏ chọn'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? const CatalogEmptyState(icon: Icons.search_off, message: 'Không tìm thấy đơn phù hợp.')
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final o = shown[i];
                          return CheckboxListTile(
                            value: _selected.contains(o.id),
                            onChanged: (v) => setState(() => v == true ? _selected.add(o.id) : _selected.remove(o.id)),
                            title: Text(
                              o.customerName ?? '(khách đã bị xóa)',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    OrderLabels(order: o),
                                    if ((perCustomer[o.customerId] ?? 0) > 1)
                                      _ManyOrdersChip(perCustomer[o.customerId]!),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [o.itemsText, o.dueText ?? 'Chưa hẹn ngày', o.code].join('\n'),
                                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                            isThreeLine: true,
                            secondary: Text(formatVnd(o.total)),
                          );
                        },
                      ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ),
              _bottomBar(all, theme),
            ],
          );
        },
      ),
    );
  }

  Widget _bottomBar(List<Order> all, ThemeData theme) {
    final chosen = all.where((o) => _selected.contains(o.id));
    final items = chosen.fold(0, (sum, o) => sum + o.itemCount);
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Đang chọn ${_selected.length} đơn · $items bánh',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.icon(
              onPressed: _selected.isEmpty || _saving ? null : _assign,
              icon: const Icon(Icons.playlist_add_check),
              label: Text(_saving ? 'Đang gán…' : 'Gán'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nhãn "Khách có X đơn" (đơn của cùng khách đứng cạnh nhau).
class _ManyOrdersChip extends StatelessWidget {
  const _ManyOrdersChip(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Text(
        'Khách có $count đơn',
        style: TextStyle(fontSize: 12, color: colors.onSecondaryContainer, fontWeight: FontWeight.w600),
      ),
    );
  }
}
