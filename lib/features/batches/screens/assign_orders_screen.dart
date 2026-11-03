import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/batch_calc.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../orders/data/order_routes.dart';
import '../../orders/models/order.dart';
import '../../orders/widgets/order_labels.dart';
import '../data/batch_repository.dart';
import '../models/batch.dart';

/// Mở màn "Gom đơn" của đợt [batchId] (route `/batches/<id>/assign`).
/// Trả về số đơn đã gán (null nếu đóng).
Future<int?> showAssignOrders(BuildContext context, String batchId) => context.push<int>('/batches/$batchId/assign');

/// Chọn nhiều đơn CHƯA GÁN ĐỢT (chỉ Mới / Chờ giao) để gom vào đợt;
/// nút "+ Tạo đơn mới" mở form đơn chọn sẵn đợt này.
class AssignOrdersScreen extends StatefulWidget {
  const AssignOrdersScreen({super.key, required this.batchId});

  final String batchId;

  @override
  State<AssignOrdersScreen> createState() => _AssignOrdersScreenState();
}

class _AssignOrdersScreenState extends State<AssignOrdersScreen> {
  static const _repo = BatchRepository();

  late final _stream = _repo.watchAssignable(widget.batchId);
  final _selected = <String>{};
  String _query = '';
  bool _saving = false;
  String? _error;

  Future<void> _assign(Set<String> ids) async {
    if (ids.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final count = await _repo.assignOrders(widget.batchId, ids);
      if (mounted) context.pop(count);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createOrder() async {
    final id = await context.push<String>(orderFormLocation(batchId: widget.batchId));
    if (id != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã tạo đơn mới trong đợt')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final batch = data.batch;
        if (batch == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(icon: Icons.bakery_dining_outlined, message: 'Đợt này không còn.'),
          );
        }
        // Bỏ chọn đơn không còn trong danh sách (ví dụ đã gán ở máy khác).
        final ids = {for (final o in data.orders) o.id};
        final selected = _selected.intersection(ids);
        return Scaffold(
          appBar: AppBar(title: Text('Gom đơn vào "${batch.name}"')),
          body: _body(context, batch, data.orders, selected),
          bottomNavigationBar: data.orders.isEmpty ? null : _bottomBar(data.orders, selected),
        );
      },
    );
  }

  Widget _body(BuildContext context, Batch batch, List<Order> all, Set<String> selected) {
    final theme = Theme.of(context);
    final late = batch.status != BatchStatus.collecting;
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
              'Đợt đang "${batch.status.label}": đơn gom vào hoặc tạo mới sẽ được đánh dấu Đơn đặt thêm'
              '${batch.status == BatchStatus.delivering ? ' và chuyển "Chờ giao"' : ''}.',
              style: TextStyle(color: Colors.orange.shade900),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _createOrder,
              icon: const Icon(Icons.add),
              label: const Text('Tạo đơn mới'),
            ),
          ),
        ),
        if (all.isEmpty)
          const Expanded(
            child: CatalogEmptyState(
              icon: Icons.inbox_outlined,
              message: 'Không có đơn nào chưa gán đợt.\n(Chỉ gom được đơn Mới / Chờ giao.)',
            ),
          )
        else ...[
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
                  onPressed: selected.isEmpty ? null : () => setState(_selected.clear),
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
                        value: selected.contains(o.id),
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
                                if ((perCustomer[o.customerId] ?? 0) > 1) _ManyOrdersChip(perCustomer[o.customerId]!),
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
        ],
      ],
    );
  }

  Widget _bottomBar(List<Order> all, Set<String> selected) {
    final theme = Theme.of(context);
    final items = all.where((o) => selected.contains(o.id)).fold(0, (sum, o) => sum + o.itemCount);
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
                'Đang chọn ${selected.length} đơn · $items bánh',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.icon(
              onPressed: selected.isEmpty || _saving ? null : () => _assign(selected),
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
