import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/order_calc.dart';
import '../../../core/platform/open_url.dart';
import '../../../core/theme/payment_palette.dart';
import '../../../core/utils/phone.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/collapsible_section.dart';
import '../../auth/data/auth_repository.dart';
import '../../orders/data/order_repository.dart';
import '../../orders/data/payment_repository.dart';
import '../../orders/models/order.dart';
import '../../orders/models/payment.dart';
import '../../orders/screens/payment_form_screen.dart';
import '../../orders/widgets/order_status_chip.dart';
import '../../orders/widgets/payment_chip.dart';
import '../../orders/widgets/status_dialogs.dart';
import '../models/delivery_board.dart';
import 'batch_chips.dart';

/// CHẾ ĐỘ GIAO BÁNH trong chi tiết đợt (bước 3.6d) – đợt "Đang giao" (và "Hoàn thành" ở chế độ
/// chỉ xem [readOnly]: không Đã giao / Hoàn tác, vẫn thu tiền được):
/// tiến độ · ô tìm · 2 tab Giao tận nơi / Khách tới lấy · thẻ giao theo khách (Chờ giao ở trên,
/// Đã giao thu gọn ở dưới) · dòng nhỏ "N đơn Treo/Hủy – xem".
/// Logic thuần: lib/features/batches/models/delivery_board.dart.
class DeliveryBoardView extends StatefulWidget {
  const DeliveryBoardView({super.key, required this.orders, required this.auth, this.readOnly = false});

  /// Mọi đơn của đợt (kể cả Treo / Hủy) – dữ liệu mới nhất từ màn chi tiết đợt.
  final List<Order> orders;
  final AuthRepository auth;
  final bool readOnly;

  @override
  State<DeliveryBoardView> createState() => _DeliveryBoardViewState();
}

class _DeliveryBoardViewState extends State<DeliveryBoardView> {
  static const _orders = OrderRepository();

  final _search = TextEditingController();
  DeliveryMethod _tab = DeliveryMethod.delivery;
  bool _showDone = false;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Bấm thẻ → chi tiết đơn (nhiều đơn → danh sách chọn).
  Future<void> _openOrders(List<Order> orders) async {
    if (orders.length == 1) {
      context.push('/orders/${orders.single.id}');
      return;
    }
    final picked = await showModalBottomSheet<Order>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final o in orders)
              ListTile(
                minTileHeight: 56,
                title: Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(o.items.map(itemSummary).join(', ')),
                trailing: OrderStatusChip(o.status),
                onTap: () => Navigator.of(context).pop(o),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) context.push('/orders/${picked.id}');
  }

  /// "Thu tiền": 1 đơn còn nợ → màn thanh toán tự điền Trả đủ; nhiều đơn → bảng "Thu đủ tất cả".
  /// Trả về true nếu đã ghi nhận.
  Future<bool> _collect(DeliveryCard card) async {
    final owing = card.ordersOwing;
    if (owing.isEmpty) return true;
    if (owing.length == 1) {
      final saved = await showPaymentForm(context, order: owing.single, auth: widget.auth, prefillFull: true);
      return saved == true;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _CollectAllSheet(card: card, auth: widget.auth),
    );
    return saved == true;
  }

  /// "Đã giao": còn nợ → hỏi "Còn X đ chưa thu"; xác nhận giờ giao; giao MỌI đơn Chờ giao của
  /// thẻ trong 1 transaction.
  Future<void> _deliver(DeliveryCard card) async {
    final awaiting = card.awaiting;
    if (awaiting.isEmpty) {
      _snack('Không có đơn Chờ giao trong thẻ này.');
      return;
    }
    if (card.due > 0) {
      final choice = await showUnpaidDeliveryDialog(context, card.due);
      if (choice == null || !mounted) return;
      if (choice == UnpaidDeliveryChoice.recordPayment && !await _collect(card)) return;
      if (!mounted) return;
    }
    final at = await showDeliveredDialog(
      context,
      title: awaiting.length == 1 ? 'Đã giao đơn này?' : 'Đã giao ${awaiting.length} đơn của ${card.customerName}?',
    );
    if (at == null) return;
    setState(() => _busy = true);
    try {
      final n = await _orders.deliverMany(awaiting.map((o) => o.id), deliveredAtUtc: at);
      _snack('Đã giao $n đơn của ${card.customerName}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undo(DeliveryCard card) async {
    final delivered = card.deliveredOrders;
    final ok = await showConfirmDialog(
      context,
      title: 'Hoàn tác giao?',
      message:
          '${delivered.length} đơn của ${card.customerName} về lại "Chờ giao" và xóa giờ giao. '
          'Dùng khi bấm nhầm.',
      confirmLabel: 'Hoàn tác',
    );
    if (!ok) return;
    final n = await _orders.undoDeliveryMany(delivered.map((o) => o.id));
    _snack('Đã hoàn tác $n đơn');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board = buildDeliveryBoard(widget.orders, query: _search.text);
    final p = board.progress;
    final tab = _tab == DeliveryMethod.delivery ? board.delivery : board.pickup;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---- Tiến độ (chỉ đơn hợp lệ) ----
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Đã giao ${p.delivered}/${p.orders} đơn · Đã thu ${formatVnd(p.paid)} / ${formatVnd(p.total)}',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: p.ratio, minHeight: 10),
                ),
              ],
            ),
          ),
        ),
        // ---- Tìm nhanh ----
        TextField(
          controller: _search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Tìm tên khách (không cần dấu) / SĐT',
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        // ---- 2 tab ----
        Row(
          children: [
            for (final m in DeliveryMethod.values) ...[
              if (m != DeliveryMethod.values.first) const SizedBox(width: 8),
              Expanded(child: _tabButton(m, (m == DeliveryMethod.delivery ? board.delivery : board.pickup).count)),
            ],
          ],
        ),
        const SizedBox(height: 12),
        // ---- Chờ giao ----
        if (tab.pending.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _search.text.isNotEmpty ? 'Không tìm thấy khách phù hợp.' : 'Không còn khách chờ giao.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        for (final card in tab.pending)
          _DeliveryCardView(
            card: card,
            readOnly: widget.readOnly,
            busy: _busy,
            onOpen: () => _openOrders(card.orders),
            onCollect: () => _collect(card),
            onDeliver: () => _deliver(card),
          ),
        // ---- Đã giao (thu gọn) – nút khung thu gọn dùng chung ----
        if (tab.done.isNotEmpty) ...[
          const SizedBox(height: 4),
          CollapsibleHeader(
            key: const ValueKey('delivery_done'),
            icon: Icons.task_alt,
            title: 'Đã giao',
            count: tab.done.length,
            expanded: _showDone,
            onTap: () => setState(() => _showDone = !_showDone),
          ),
          const SizedBox(height: 8),
          if (_showDone)
            for (final card in tab.done)
              _DoneCardView(
                card: card,
                readOnly: widget.readOnly,
                onOpen: () => _openOrders(card.orders),
                onCollect: () => _collect(card),
                onUndo: () => _undo(card),
              ),
        ],
        // ---- Đơn Treo / Hủy: không có thẻ, chỉ 1 mục thu gọn (bấm mở danh sách) ----
        if (board.invalid.isNotEmpty)
          CollapsibleSection(
            key: const ValueKey('delivery_invalid'),
            icon: Icons.block,
            title: 'Đơn Treo / Hủy',
            count: board.invalid.length,
            children: [
              for (final o in board.invalid)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    minTileHeight: 56,
                    title: Text(
                      o.customerName ?? '(khách đã bị xóa)',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(o.items.map(itemSummary).join(', ')),
                    trailing: OrderStatusChip(o.status),
                    onTap: () => context.push('/orders/${o.id}'),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _tabButton(DeliveryMethod m, int count) {
    final label = Text(
      '${m.label} ($count)',
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final icon = Icon(m == DeliveryMethod.delivery ? Icons.local_shipping : Icons.storefront);
    return m == _tab
        ? FilledButton.icon(onPressed: () {}, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: () => setState(() => _tab = m), icon: icon, label: label);
  }
}

/// Số tiền to theo thanh toán của thẻ: "Còn X đ" / "✓ Đã trả đủ" / "Dư X đ".
class _BigMoney extends StatelessWidget {
  const _BigMoney(this.card, {this.small = false});

  final DeliveryCard card;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final status = card.paymentStatus;
    final ink = paymentInkColor(status);
    final base = small ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.headlineSmall;
    final style = base?.copyWith(fontWeight: FontWeight.w800, color: ink);
    final text = switch (status) {
      PaymentStatus.paid => '✓ Đã trả đủ',
      PaymentStatus.overpaid => 'Dư ${formatVnd(card.paid - card.total)}',
      _ => 'Còn ${formatVnd(card.due)}',
    };
    return Text(text, style: style, textAlign: TextAlign.right);
  }
}

/// Thẻ giao (chưa giao xong): khách, gọi / Zalo, địa chỉ (mở bản đồ), hẹn, người giao, bánh,
/// ghi chú nổi bật, tiền to, nút "Thu tiền" + "Đã giao".
class _DeliveryCardView extends StatelessWidget {
  const _DeliveryCardView({
    required this.card,
    required this.readOnly,
    required this.busy,
    required this.onOpen,
    required this.onCollect,
    required this.onDeliver,
  });

  final DeliveryCard card;
  final bool readOnly;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onCollect;
  final VoidCallback onDeliver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final phone = card.phone;
    final address = card.address;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: paymentRowColor(card.paymentStatus),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: card.hasLateAddition
              ? BoxDecoration(
                  border: Border(left: BorderSide(color: lateAdditionColor, width: 6)),
                )
              : null,
          padding: EdgeInsets.fromLTRB(card.hasLateAddition ? 10 : 14, 10, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.customerName,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (phone != null && phone.isNotEmpty) ...[
                    IconButton(
                      tooltip: 'Gọi ${formatVnPhone(phone)}',
                      icon: const Icon(Icons.call),
                      onPressed: () => callPhone(phone),
                    ),
                    IconButton(tooltip: 'Mở Zalo', icon: const Icon(Icons.chat), onPressed: () => openZalo(phone)),
                  ],
                ],
              ),
              if (card.method == DeliveryMethod.delivery && address != null)
                InkWell(
                  onTap: () => openMaps(address),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.place, size: 20, color: theme.colorScheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            address,
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              decoration: TextDecoration.underline,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (card.dueText != null) _IconLine(Icons.schedule, card.dueText!, color: muted),
              if (card.shippers.isNotEmpty)
                _IconLine(Icons.delivery_dining, 'Người giao: ${card.shippers.join(', ')}', color: muted),
              const SizedBox(height: 6),
              Text(card.itemsSummary, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              for (final note in card.notes)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.sticky_note_2_outlined, size: 18, color: Colors.brown.shade900),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          note,
                          style: TextStyle(color: Colors.brown.shade900, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (card.hasLateAddition) const LateAdditionChip(),
                        if (card.orders.length > 1) Text('${card.orders.length} đơn', style: TextStyle(color: muted)),
                      ],
                    ),
                  ),
                  Flexible(flex: 2, child: _BigMoney(card)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (card.ordersOwing.isNotEmpty)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : onCollect,
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Thu tiền'),
                      ),
                    ),
                  if (card.ordersOwing.isNotEmpty && !readOnly && card.awaiting.isNotEmpty) const SizedBox(width: 8),
                  if (!readOnly && card.awaiting.isNotEmpty)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : onDeliver,
                        icon: const Icon(Icons.task_alt),
                        label: const Text('Đã giao'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thẻ đã giao (thu gọn): khách, giờ giao, tiền, "Thu tiền" nếu còn nợ, "Hoàn tác giao".
class _DoneCardView extends StatelessWidget {
  const _DoneCardView({
    required this.card,
    required this.readOnly,
    required this.onOpen,
    required this.onCollect,
    required this.onUndo,
  });

  final DeliveryCard card;
  final bool readOnly;
  final VoidCallback onOpen;
  final VoidCallback onCollect;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = card.deliveredAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: paymentRowColor(card.paymentStatus),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.customerName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        if (at != null)
                          Text(
                            'Giao lúc ${formatVnDateTime(at)}',
                            style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                  ),
                  Flexible(child: _BigMoney(card, small: true)),
                ],
              ),
              if (card.ordersOwing.isNotEmpty || !readOnly)
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    if (card.ordersOwing.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: onCollect,
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Thu tiền'),
                      ),
                    if (!readOnly)
                      TextButton.icon(
                        onPressed: onUndo,
                        icon: const Icon(Icons.undo),
                        label: const Text('Hoàn tác giao'),
                        style: TextButton.styleFrom(foregroundColor: theme.colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine(this.icon, this.text, {this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

/// "Thu tiền" thẻ nhiều đơn: liệt kê từng đơn còn bao nhiêu (bấm 1 đơn để thu riêng) + chọn hình
/// thức (mặc định Tiền mặt) + "Thu đủ tất cả" → 1 lần trả cho MỖI đơn còn nợ trong 1 transaction.
class _CollectAllSheet extends StatefulWidget {
  const _CollectAllSheet({required this.card, required this.auth});

  final DeliveryCard card;
  final AuthRepository auth;

  @override
  State<_CollectAllSheet> createState() => _CollectAllSheetState();
}

class _CollectAllSheetState extends State<_CollectAllSheet> {
  PaymentMethod _method = PaymentMethod.cash;
  bool _saving = false;

  Future<void> _payAll() async {
    final userId = widget.auth.userId;
    if (userId == null || _saving) return;
    setState(() => _saving = true);
    try {
      await const PaymentRepository().payAllRemaining(
        widget.card.ordersOwing.map((o) => o.id),
        method: _method,
        paidAtUtc: DateTime.now().toUtc(),
        userId: userId,
        userName: widget.auth.displayName,
      );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _payOne(Order order) async {
    final saved = await showPaymentForm(context, order: order, auth: widget.auth, prefillFull: true);
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owing = widget.card.ordersOwing;
    final due = owing.fold(0, (n, o) => n + o.amountDue);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Thu tiền – ${widget.card.customerName}',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final o in owing)
                  ListTile(
                    minTileHeight: 56,
                    contentPadding: EdgeInsets.zero,
                    title: Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(o.items.map(itemSummary).join(', ')),
                    trailing: Text(
                      'Còn ${formatVnd(o.amountDue)}',
                      style: TextStyle(fontWeight: FontWeight.w800, color: theme.colorScheme.error),
                    ),
                    onTap: () => _payOne(o),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Hình thức', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in PaymentMethod.values) ...[
                if (m != PaymentMethod.values.first) const SizedBox(width: 8),
                Expanded(
                  child: m == _method
                      ? FilledButton.icon(onPressed: () {}, icon: Icon(paymentMethodIcon(m)), label: Text(m.label))
                      : OutlinedButton.icon(
                          onPressed: () => setState(() => _method = m),
                          icon: Icon(paymentMethodIcon(m)),
                          label: Text(m.label),
                        ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving ? null : _payAll,
              icon: const Icon(Icons.done_all),
              label: Text(_saving ? 'Đang ghi…' : 'Thu đủ tất cả (${formatVnd(due)})'),
            ),
          ),
        ],
      ),
    );
  }
}
