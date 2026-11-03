import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../batches/models/batch.dart';
import '../../batches/widgets/batch_chips.dart';
import '../../stores/data/store_session.dart';
import '../data/order_repository.dart';
import '../models/order.dart';
import '../models/order_list.dart';
import '../widgets/order_list_tile.dart';

/// Tab Đơn hàng: MẶC ĐỊNH NHÓM THEO ĐỢT ("Chưa gán đợt" đầu tiên → đợt đang chạy theo ngày
/// giao dự kiến → đợt Hoàn thành thu gọn), bộ lọc trạng thái, ô tìm, dòng tóm tắt.
/// Logic thuần: lib/features/orders/models/order_list.dart.
/// Bộ lọc, chữ đang tìm, nhóm thu / mở, vị trí cuộn được giữ khi chuyển tab
/// (tab nằm trong StatefulShellRoute.indexedStack nên State không bị hủy).
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key, required this.session});

  final StoreSession session;

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  static const _repo = OrderRepository();

  String? _storeId;
  Stream<({List<Order> orders, Map<String, Batch> batches})>? _stream;

  OrderFilter _filter = OrderFilter.active;
  PaymentFilter _payment = PaymentFilter.all;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// Nhóm người dùng đã bấm thu / mở (đảo so với mặc định).
  final _toggled = <String>{};

  Stream<({List<Order> orders, Map<String, Batch> batches})> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchList(storeId);
    }
    return _stream!;
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _searching => _search.text.trim().isNotEmpty;

  bool _isOpen(OrderGroup g) {
    if (_searching) return true; // đang tìm: tự mở mọi nhóm có kết quả
    final byDefault = !g.collapsedByDefault;
    return _toggled.contains(g.key) ? !byDefault : byDefault;
  }

  void _toggle(OrderGroup g) => setState(() => _toggled.contains(g.key) ? _toggled.remove(g.key) : _toggled.add(g.key));

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    if (store == null) return const SizedBox.shrink();
    return Scaffold(
      body: StreamBuilder(
        stream: _streamFor(store.storeId),
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          if (data.orders.isEmpty) {
            return const CatalogEmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'Chưa có đơn nào.\nBấm nút + để tạo đơn.',
            );
          }
          final view = buildOrderList(
            data.orders,
            data.batches,
            filter: _filter,
            payment: _payment,
            query: _search.text,
          );
          return _list(context, view);
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Tạo đơn',
        onPressed: () => context.push('/orders/new'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _list(BuildContext context, OrderListView view) {
    final theme = Theme.of(context);
    // Danh sách phẳng (tiêu đề nhóm + dòng đơn) cho ListView.builder: chỉ dựng phần đang thấy.
    final rows = <Widget Function()>[];
    for (final g in view.groups) {
      final open = _isOpen(g);
      rows.add(() => _GroupHeader(group: g, open: open, onToggle: () => _toggle(g)));
      if (open) {
        for (final o in g.orders) {
          rows.add(() => OrderListTile(order: o, showBatch: false, background: g.color.row));
        }
      }
    }
    final t = view.totals;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Tìm mã đơn, tên khách (không cần dấu), SĐT',
              suffixIcon: _searching
                  ? IconButton(
                      tooltip: 'Xóa tìm',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    )
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final f in OrderFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${f.label} (${view.filterCounts[f] ?? 0})'),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        // Hàng chip thứ hai: lọc thanh toán (kết hợp với lọc trạng thái + tìm).
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text('Thanh toán:', style: theme.textTheme.labelLarge),
              ),
              for (final p in PaymentFilter.values)
                // Chip "Trả dư" chỉ hiện khi có đơn trả dư (hoặc đang chọn nó).
                if (p != PaymentFilter.overpaid || (view.paymentCounts[p] ?? 0) > 0 || _payment == p)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${p.label} (${view.paymentCounts[p] ?? 0})'),
                    selected: _payment == p,
                    onSelected: (_) => setState(() => _payment = p),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${t.count} đơn · ${t.items} bánh · ${formatVnd(t.amount)} · '
              'Đã thu ${formatVnd(t.paid)} · Còn ${formatVnd(t.due)}'
              '${t.invalidCount > 0 ? ' (${t.invalidCount} đơn Treo / Hủy không tính vào tổng)' : ''}',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        Expanded(
          child: view.groups.isEmpty
              ? CatalogEmptyState(
                  icon: Icons.search_off,
                  message: _searching
                      ? 'Không tìm thấy đơn phù hợp trong "${_filter.label}".'
                      : 'Không có đơn "${_filter.label}".',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => rows[i](),
                ),
        ),
      ],
    );
  }
}

/// Tiêu đề nhóm: "Chưa gán đợt" (nền xám nổi bật) hoặc đợt (tên – bấm để mở đợt, nhãn
/// trạng thái, ngày giao dự kiến) + "X đơn · Y bánh · Z đ". Bấm để thu / mở.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group, required this.open, required this.onToggle});

  final OrderGroup group;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final t = group.totals;
    final batch = group.batch;
    final summary = Text(
      '${t.count} đơn · ${t.items} bánh · ${formatVnd(t.amount)}'
      '${t.due > 0 ? ' · còn ${formatVnd(t.due)}' : ''}',
    );

    final Widget title;
    if (group.isUnassigned) {
      title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.inbox_outlined, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Chưa gán đợt (${t.count})',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          summary,
        ],
      );
    } else {
      final name = batch?.name ?? group.orders.first.batchName ?? '(đợt không còn)';
      title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => context.push('/batches/${group.batchId}'),
            child: Text(
              name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: group.color.ink,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (batch != null) BatchStatusChip(batch.status),
              Text(batch?.expectedText ?? 'Chưa có ngày giao', style: TextStyle(color: colors.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 2),
          summary,
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Material(
        color: group.color.header,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(child: title),
                Icon(open ? Icons.expand_less : Icons.expand_more, semanticLabel: open ? 'Thu gọn' : 'Mở'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
