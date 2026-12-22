import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/cooking_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/data/calc_data_repository.dart';
import '../../../core/platform/local_prefs.dart';
import '../../../core/share/summary_texts.dart';
import '../../../core/calc/order_calc.dart';
import '../../../core/calc/profit_calc.dart';
import '../../../core/theme/payment_palette.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/collapsible_section.dart';
import '../../../core/widgets/requirements_view.dart';
import '../../../core/widgets/share_preview_sheet.dart';
import '../../auth/data/auth_repository.dart';
import '../../orders/data/order_routes.dart';
import '../../orders/models/order.dart';
import '../../../core/widgets/striped_table.dart';
import '../../orders/widgets/order_labels.dart';
import '../data/batch_repository.dart';
import '../../purchases/data/purchase_repository.dart';
import '../../purchases/models/shopping.dart';
import '../../purchases/widgets/batch_pick_sheet.dart';
import '../data/cooking_repository.dart';
import '../data/expense_repository.dart';
import '../data/profit_repository.dart';
import '../models/batch.dart';
import '../models/cooking_round.dart';
import '../widgets/batch_chips.dart';
import '../widgets/delivery_board_view.dart';
import '../widgets/expense_sheets.dart';
import '../widgets/profit_section.dart';
import 'assign_orders_screen.dart';
import 'cooking_round_form_screen.dart';

/// Chi tiết đợt: thông tin + đổi trạng thái, đơn trong đợt, bánh cần nấu,
/// nguyên liệu dự kiến, tổng tiền, xóa đợt.
class BatchDetailScreen extends StatefulWidget {
  const BatchDetailScreen({super.key, required this.batchId, required this.auth});

  final String batchId;

  /// Người đang đăng nhập (thu tiền trong chế độ giao bánh).
  final AuthRepository auth;

  @override
  State<BatchDetailScreen> createState() => _BatchDetailScreenState();
}

class _BatchDetailScreenState extends State<BatchDetailScreen> {
  static const _repo = BatchRepository();

  late final Stream<BatchWithOrders?> _stream = _repo.watchOne(widget.batchId);
  // Dữ liệu công thức cho "Nguyên liệu dự kiến": NGHE 1 LẦN trong State và giữ bản mới nhất.
  // KHÔNG đặt luồng này trong StreamBuilder giữa danh sách: khi đợt từ 0 lên 1 đơn, các mục phía
  // trên mọc thêm → StreamBuilder bị dựng lại và nghe lại cùng 1 luồng → lỗi "Stream has already
  // been listened to" → thân màn trắng (lỗi 3.6c).
  StreamSubscription<CalcData>? _calcSub;
  String? _calcStoreId;
  CalcData? _calc;

  void _watchCalc(String storeId) {
    if (_calcStoreId == storeId) return;
    _calcStoreId = storeId;
    _calcSub?.cancel();
    _calcSub = watchCalcData(storeId).listen((data) {
      if (mounted) setState(() => _calc = data);
    });
  }

  // Lượt nấu của đợt (bước 4.1) – cũng NGHE 1 LẦN trong State, giữ bản mới nhất.
  StreamSubscription<List<CookingRound>>? _cookingSub;
  List<CookingRound>? _rounds;

  // Đi chợ của đợt (bước 5.1) – NGHE 1 LẦN trong State (cần storeId → bắt đầu khi có dữ liệu đợt).
  StreamSubscription<BatchShopping>? _shopSub;
  BatchShopping? _shopping;

  void _watchShopping(String storeId) {
    if (_shopSub != null) return;
    _shopSub = const PurchaseRepository().watchBatchShopping(widget.batchId, storeId).listen((s) {
      if (mounted) setState(() => _shopping = s);
    });
  }

  /// Mục "Đi chợ (N phiếu)" + nút "Đi chợ" / hộp nhắc "Còn thiếu N món" + "Đi chợ bổ sung".
  List<Widget> _shoppingSection(BuildContext context, Batch batch) {
    _watchShopping(batch.storeId);
    final theme = Theme.of(context);
    final shop = _shopping;
    final open = batch.status != BatchStatus.completed;
    return [
      if (shop != null && shop.shares.isNotEmpty && shop.missingCount > 0)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Còn thiếu ${shop.missingCount} món nguyên liệu',
                style: TextStyle(color: Colors.brown.shade900, fontWeight: FontWeight.w800, fontSize: 16),
              ),
              Text('Ví dụ có đơn đặt thêm sau khi đã đi chợ.', style: TextStyle(color: Colors.brown.shade900)),
              if (open) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => startShopping(context, batch, onlyThisBatch: true),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('Đi chợ bổ sung'),
                ),
              ],
            ],
          ),
        ),
      CollapsibleSection(
        key: const ValueKey('batch_shopping'),
        icon: Icons.shopping_cart_outlined,
        title: 'Đi chợ',
        count: shop?.shares.length ?? 0,
        children: [
          if (shop == null)
            const LinearProgressIndicator()
          else if (shop.shares.isEmpty)
            Text('Chưa có phiếu đi chợ nào cho đợt này.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant))
          else ...[
            for (final s in shop.shares)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(s.purchase.purchasedAtText, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${s.purchase.items.length} món · phiếu ${formatVnd(s.purchase.total)}'
                    '${s.purchase.batchIds.length > 1 ? ' (chung ${s.purchase.batchIds.length} đợt)' : ''}',
                  ),
                  trailing: Text(
                    formatVnd(s.amount),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  onTap: () => context.push('/purchases/${s.purchase.id}'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Tiền đi chợ chia cho đợt này: ${formatVnd(shop.total)}',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    ];
  }

  // Lời / lỗ của đợt (bước 5.3) – NGHE 1 LẦN trong State (cần storeId → bắt đầu khi có dữ liệu đợt).
  StreamSubscription<BatchProfit>? _profitSub;
  BatchProfit? _profit;

  /// Mục "Lời / lỗ": có ở MỌI trạng thái; đợt Hoàn thành → mở sẵn + đặt lên trên cùng (khóa theo
  /// trạng thái Hoàn thành để tự mở khi vừa Hoàn thành).
  Widget _profitSection(Batch batch) {
    _profitSub ??= const ProfitRepository().watchBatchProfit(widget.batchId, batch.storeId).listen((p) {
      if (mounted) setState(() => _profit = p);
    });
    final completed = batch.status == BatchStatus.completed;
    return ProfitSection(key: ValueKey('batch_profit_$completed'), profit: _profit, completed: completed);
  }

  // Chi phí khác của đợt (bước 5.2) – NGHE 1 LẦN trong State.
  StreamSubscription<List<BatchExpense>>? _expenseSub;
  List<BatchExpense>? _expenses;

  /// Mục thu gọn "Chi phí khác (N) · tổng X đ" – có ở MỌI trạng thái đợt (kể cả Hoàn thành).
  Widget _expenseSection(BuildContext context, Batch batch) {
    final theme = Theme.of(context);
    final list = _expenses;
    final total = (list ?? const <BatchExpense>[]).fold(0, (sum, e) => sum + e.amount);
    return CollapsibleSection(
      key: const ValueKey('batch_expenses'),
      icon: Icons.payments_outlined,
      title: 'Chi phí khác · tổng ${formatVnd(total)}',
      count: list?.length ?? 0,
      children: [
        if (list == null)
          const LinearProgressIndicator()
        else if (list.isEmpty)
          Text(
            'Chưa có chi phí khác (gas, củi, công nấu…).',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          )
        else
          for (final e in list)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                minTileHeight: 56,
                title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Text(formatVnd(e.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                onTap: () => showExpenseSheet(context, batch: batch, existing: e),
              ),
            ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => showExpenseSheet(context, batch: batch),
              icon: const Icon(Icons.add),
              label: const Text('Thêm chi phí'),
            ),
            OutlinedButton.icon(
              onPressed: () => showSplitExpenseSheet(context, batch: batch),
              icon: const Icon(Icons.call_split),
              label: const Text('Chia cho nhiều đợt'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _expenseSub = const ExpenseRepository().watchByBatch(widget.batchId).listen((list) {
      if (mounted) setState(() => _expenses = list);
    });
    _cookingSub = const CookingRepository().watchByBatch(widget.batchId).listen((rounds) {
      if (mounted) setState(() => _rounds = rounds);
    });
  }

  @override
  void dispose() {
    _calcSub?.cancel();
    _cookingSub?.cancel();
    _shopSub?.cancel();
    _expenseSub?.cancel();
    _profitSub?.cancel();
    super.dispose();
  }

  /// "Gửi tổng kết đợt" (bước 6.2): chọn phần (tick sẵn theo trạng thái, nhớ trên máy theo trạng
  /// thái) → xem trước → Chia sẻ / Sao chép. Chỉ GHÉP CHỮ từ số liệu màn đang có (summary_texts).
  Future<void> _shareSummary(BatchWithOrders data) async {
    final batch = data.batch;
    final prefKey = 'batch_summary_parts_${batch.status.code}';
    final rounds = _rounds ?? const <CookingRound>[];
    final cookedItems = rounds.expand((r) => r.cookedItems).toList();
    final valid = data.orders.where((o) => o.status.isValid).toList();
    final summaryData = BatchSummaryData(
      name: batch.name,
      status: batch.status,
      expectedDate: batch.expectedDate,
      summary: data.summary,
      cookingRows: cookingRows(
        data.summary.products,
        cookedByProduct(cookedItems),
        names: {for (final i in cookedItems) i.productId: i.name ?? ''},
      ),
      hasCookingRounds: rounds.isNotEmpty,
      toBuy: _shopping?.toBuy,
      delivered: valid.where((o) => o.status == OrderStatus.delivered).length,
      paid: valid.fold(0, (sum, o) => sum + o.paidAmount),
      due: valid.fold(0, (sum, o) => sum + o.amountDue),
      profit: _profit,
    );
    final now = DateTime.now().toUtc();
    await showSharePreviewSheet<SummaryPart>(
      context,
      title: 'Gửi tổng kết đợt',
      options: SummaryPart.values,
      initial: decodeSummaryParts(readLocalPref(prefKey)) ?? defaultSummaryParts(batch.status),
      labelOf: (p) => p.label,
      buildText: (parts) => batchSummaryText(summaryData, parts, nowUtc: now),
      onChanged: (parts) => writeLocalPref(prefKey, encodeSummaryParts(parts)),
    );
  }

  /// Mở form ghi số đã nấu (thêm lượt / sửa lượt [round]).
  Future<void> _openCookingForm(BatchWithOrders data, List<CookingRow> rows, {CookingRound? round}) async {
    final lines = [
      for (final r in rows)
        if (r.total > 0 || (round?.items.any((i) => i.productId == r.productId) ?? false))
          CookingFormLine(productId: r.productId, name: r.name, missing: r.missing),
    ];
    final saved = await showCookingRoundForm(
      context,
      batchId: data.batch.id,
      storeId: data.batch.storeId,
      lines: lines,
      round: round,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(round == null ? 'Đã ghi số đã nấu' : 'Đã lưu lượt ${round.roundNo}')));
    }
  }

  Future<void> _changeStatus(BatchWithOrders data, BatchStatus to, {required bool back}) async {
    final batch = data.batch;
    final lateCount = data.orders.where((o) => o.isLateAddition).length;
    final newCount = data.orders.where((o) => o.status == OrderStatus.newOrder).length;
    final awaitingCount = data.orders.where((o) => o.status == OrderStatus.awaitingDelivery).length;
    final undelivered = [
      for (final o in data.orders)
        if (isUndeliveredValid(o.status.code)) o.code,
    ];

    // Lùi Đang giao → Nấu bánh: hỏi thêm có đưa đơn Chờ giao về Mới không (mặc định có).
    if (back && offersDemoteAwaiting(batch.status, to)) {
      final demote = await _askDemote(to, awaitingCount);
      if (demote == null) return;
      await _repo.setStatus(batch.id, to, demoteAwaiting: demote);
      return;
    }

    final message = back
        ? 'Dùng khi bấm nhầm. Đợt sẽ lùi về "${to.label}".\n\n'
              '${clearsLateFlags(batch.status, to) ? (lateCount > 0 ? 'Có $lateCount đơn đặt thêm sẽ chuyển thành đơn chính.' : 'Không có đơn đặt thêm nào.') : 'Nhãn Đơn đặt thêm và trạng thái các đơn giữ nguyên.'}'
        : switch (to) {
            BatchStatus.cooking =>
              'Đợt chuyển sang "Nấu bánh".\n\n'
                  'Các đơn đang có trong đợt là đơn chính. '
                  'Đơn gán vào sau thời điểm này sẽ được đánh dấu Đơn đặt thêm.',
            BatchStatus.delivering =>
              'Đợt chuyển sang "Đang giao".\n\n'
                  '${newCount > 0 ? '$newCount đơn sẽ chuyển sang Chờ giao. ' : ''}'
                  'Đơn Treo / Hủy / Đã giao giữ nguyên.\n\n'
                  'Đơn gán vào lúc này sẽ là Chờ giao và được đánh dấu Đơn đặt thêm.',
            BatchStatus.completed =>
              '${undelivered.isEmpty ? '' : 'Còn ${undelivered.length} đơn chưa Đã giao: ${listCodesShort(undelivered)}.\n'
                            'Các đơn này KHÔNG tự chuyển Đã giao.\n\n'}'
                  'Đợt chuyển sang "Hoàn thành" và KHÔNG nhận thêm đơn nữa.\n\n'
                  'Nếu bấm nhầm có thể lùi lại.',
            BatchStatus.collecting => '',
          };
    final ok = await showConfirmDialog(
      context,
      title: back ? 'Lùi về "${to.label}"?' : '${nextStepLabel(batch.status)}?',
      message: message,
      confirmLabel: back
          ? 'Lùi lại'
          : (to == BatchStatus.completed && undelivered.isNotEmpty ? 'Vẫn hoàn thành' : nextStepLabel(batch.status)!),
    );
    if (ok) await _repo.setStatus(batch.id, to);
  }

  /// Hộp lùi Đang giao → Nấu bánh, có ô "Chuyển X đơn Chờ giao về Mới" (mặc định chọn).
  /// Trả về lựa chọn (true / false) hoặc null khi bấm Không.
  Future<bool?> _askDemote(BatchStatus to, int awaitingCount) {
    var demote = true;
    return showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Lùi về "${to.label}"?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Dùng khi bấm nhầm. Nhãn Đơn đặt thêm giữ nguyên; đơn Đã giao giữ nguyên.'),
              if (awaitingCount > 0)
                InkWell(
                  onTap: () => setState(() => demote = !demote),
                  child: Row(
                    children: [
                      Checkbox(value: demote, onChanged: (v) => setState(() => demote = v ?? true)),
                      Flexible(child: Text('Chuyển $awaitingCount đơn Chờ giao về Mới')),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Không')),
            FilledButton(onPressed: () => Navigator.of(context).pop(demote), child: const Text('Lùi lại')),
          ],
        ),
      ),
    );
  }

  Future<void> _gather(Batch batch) async {
    final count = await showAssignOrders(context, batch.id);
    if (count != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã gom $count đơn vào đợt')));
    }
  }

  /// Form tạo đơn chọn sẵn đợt này; lưu xong quay về đây.
  Future<void> _createOrder(Batch batch) async {
    final id = await context.push<String>(orderFormLocation(batchId: batch.id));
    if (id != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã tạo đơn mới trong đợt')));
    }
  }

  Future<void> _removeOrder(Order order) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Bỏ đơn khỏi đợt?',
      message:
          'Đơn ${order.code} (${order.customerName ?? ''}) vẫn còn, chỉ chuyển về "Chưa gán đợt"'
          '${order.status == OrderStatus.awaitingDelivery ? ' và trạng thái về "Mới"' : ''}.',
      confirmLabel: 'Bỏ khỏi đợt',
    );
    if (ok) await _repo.removeOrder(order.id);
  }

  /// Lọc nhanh danh sách đơn (Tất cả / Mới / Chờ giao / Đã giao / Treo / Hủy) – nhớ trên máy.
  static const _orderFilterKey = 'batch_order_filter';
  BatchOrderFilter _orderFilter = BatchOrderFilter.fromCode(readLocalPref(_orderFilterKey));

  void _setOrderFilter(BatchOrderFilter filter) {
    writeLocalPref(_orderFilterKey, filter.code);
    setState(() => _orderFilter = filter);
  }

  /// Cách sắp xếp bảng "Bánh cần nấu" / topping – nhớ trên máy (localStorage).
  static const _countSortKey = 'batch_count_sort';
  CountSort _countSort = CountSort.fromCode(readLocalPref(_countSortKey));

  void _setCountSort(CountSort sort) {
    writeLocalPref(_countSortKey, sort.code);
    setState(() => _countSort = sort);
  }

  /// Khách đang mở nhóm (mặc định thu gọn).
  final _expanded = <String>{};

  /// Đơn hợp lệ: đơn chính trước, đơn đặt thêm sau; khách có ≥ 2 đơn gom thành 1 dòng nhóm
  /// (bấm để mở / thu). Nhóm chỉ để hiển thị – KHÔNG gộp dữ liệu đơn.
  List<Widget> _validOrderList(List<Order> valid) {
    final sorted = [...valid.where((o) => !o.isLateAddition), ...valid.where((o) => o.isLateAddition)];
    final groups = groupKeepingOrder(sorted, (o) => o.customerId);
    Widget tile(Order o) => _OrderTile(order: o, onRemove: () => _removeOrder(o), onToggleLate: () => _toggleLate(o));

    final widgets = <Widget>[];
    var lateHeaderShown = false;
    for (final group in groups) {
      final lateOnly = group.every((o) => o.isLateAddition);
      if (lateOnly && !lateHeaderShown) {
        lateHeaderShown = true;
        final count = groups.where((g) => g.every((o) => o.isLateAddition)).fold(0, (n, g) => n + g.length);
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'Đơn đặt thêm ($count)',
              style: TextStyle(color: lateAdditionColor, fontWeight: FontWeight.w700),
            ),
          ),
        );
      }
      if (group.length == 1) {
        widgets.add(tile(group.single));
        continue;
      }
      final customerId = group.first.customerId;
      final open = _expanded.contains(customerId);
      widgets.add(
        _CustomerGroupRow(
          orders: group,
          expanded: open,
          onTap: () => setState(() => open ? _expanded.remove(customerId) : _expanded.add(customerId)),
        ),
      );
      if (open) {
        for (final o in group) {
          widgets.add(Padding(padding: const EdgeInsets.only(left: 16), child: tile(o)));
        }
      }
    }
    return widgets;
  }

  Future<void> _toggleLate(Order order) async {
    final toLate = !order.isLateAddition;
    final ok = await showConfirmDialog(
      context,
      title: toLate ? 'Đổi thành đơn đặt thêm?' : 'Đổi thành đơn chính?',
      message:
          'Đơn ${order.code} (${order.customerName ?? ''}) sẽ được tính vào nhóm '
          '"${toLate ? 'Đơn đặt thêm' : 'Đơn chính'}".',
      confirmLabel: 'Đổi',
    );
    if (ok) await _repo.setLateAddition(order.id, late: toLate);
  }

  Future<void> _delete(Batch batch) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa đợt?',
      message: 'Xóa hẳn đợt "${batch.name}". Không hoàn tác được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    try {
      await _repo.delete(batch.id);
      if (mounted) context.pop();
    } on StateError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final data = snapshot.data;
        if (data == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.bakery_dining_outlined,
              message: 'Không tìm thấy đợt này (có thể đã bị xóa).',
            ),
          );
        }
        final batch = data.batch;
        return Scaffold(
          appBar: AppBar(
            title: Text(batch.name),
            actions: [
              IconButton(
                tooltip: 'Sửa đợt',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/batches/${batch.id}/edit'),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Center(
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child: _body(context, data)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// "Bánh cần nấu" + topping + "Nguyên liệu dự kiến".
  /// [showCooked]: có phần nấu bánh (bước 4.1) – cột Đã nấu / Còn thiếu + tiến độ (khi đã có lượt),
  /// nút "+ Ghi số đã nấu", danh sách lượt ([roundsReadOnly]: chỉ xem, ví dụ đợt Hoàn thành).
  /// [collapseExtras]: topping + nguyên liệu THU GỌN mặc định (chế độ nấu bánh).
  List<Widget> _cookingInfo(
    BuildContext context,
    BatchWithOrders data, {
    bool showCooked = false,
    bool roundsReadOnly = false,
    bool collapseExtras = false,
  }) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final batch = data.batch;
    final s = data.summary;
    final valid = data.orders.where((o) => o.status.isValid);
    final rounds = showCooked ? (_rounds ?? const <CookingRound>[]) : const <CookingRound>[];
    final hasRounds = rounds.isNotEmpty;
    final cookedItems = rounds.expand((r) => r.cookedItems).toList();
    final rows = cookingRows(
      s.products,
      cookedByProduct(cookedItems),
      names: {for (final i in cookedItems) i.productId: i.name ?? ''},
    );
    final progress = CookingProgress.of(rows);

    final toppingTable = _SplitTable(firstHeader: 'Topping (phần)', rows: sortCounts(s.toppings, _countSort));
    final requirements = Builder(
      builder: (context) {
        _watchCalc(batch.storeId);
        final calc = _calc;
        if (calc == null) return const LinearProgressIndicator();
        return _Requirements(data: calc, orders: valid.toList());
      },
    );
    Widget collapsible(String key, String title, IconData icon, List<Widget> children, {int? count}) =>
        CollapsibleSection(key: ValueKey(key), title: title, icon: icon, count: count, children: children);

    return [
      // ---- Tiến độ ước chừng (chỉ khi đã có lượt nấu) ----
      if (hasRounds) ...[
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Đã nấu ~${formatVnNumber(progress.cooked)}/${formatVnNumber(progress.needed)} bánh',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: progress.ratio, minHeight: 10),
                ),
              ],
            ),
          ),
        ),
      ],

      // ---- Bánh cần nấu ----
      const SectionTitle('Bánh cần nấu'),
      if (rows.isEmpty)
        Text('Chưa có bánh nào.', style: muted)
      else ...[
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final sort in CountSort.values)
              ChoiceChip(label: Text(sort.label), selected: _countSort == sort, onSelected: (_) => _setCountSort(sort)),
          ],
        ),
        const SizedBox(height: 8),
        if (hasRounds)
          _CookingTable(rows: sortCookingRows(rows, _countSort))
        else
          _SplitTable(firstHeader: 'Bánh', rows: sortCounts(s.products, _countSort)),
        if (showCooked && !hasRounds)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Chưa ghi số đã nấu (không bắt buộc)', style: muted.copyWith(fontStyle: FontStyle.italic)),
          ),
      ],
      if (showCooked && !roundsReadOnly && s.products.isNotEmpty) ...[
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _openCookingForm(data, rows),
            icon: const Icon(Icons.add),
            label: const Text('Ghi số đã nấu'),
          ),
        ),
      ],

      // ---- Các lượt nấu (mới nhất trước) ----
      if (hasRounds) ...[
        const SectionTitle('Các lượt nấu'),
        for (final r in rounds)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.soup_kitchen_outlined),
              title: Text(r.summary),
              subtitle: (r.note?.isNotEmpty ?? false) ? Text(r.note!) : null,
              trailing: roundsReadOnly ? null : const Icon(Icons.edit_outlined, size: 18),
              onTap: roundsReadOnly ? null : () => _openCookingForm(data, rows, round: r),
            ),
          ),
      ],

      // ---- Topping ----
      if (s.toppings.isNotEmpty)
        if (collapseExtras)
          collapsible('cooking_toppings', 'Topping', Icons.cookie_outlined, [toppingTable], count: s.toppings.length)
        else ...[
          const SizedBox(height: 12),
          toppingTable,
        ],

      // ---- Nguyên liệu dự kiến ----
      if (collapseExtras)
        collapsible('cooking_requirements', 'Nguyên liệu dự kiến', Icons.egg_outlined, [requirements])
      else ...[
        const SectionTitle('Nguyên liệu dự kiến'),
        requirements,
      ],
    ];
  }

  /// Danh sách đơn trong đợt có hàng chip lọc nhanh (bố cục thường; chế độ nấu bánh: nằm trong
  /// "Xem đơn hàng (N)").
  List<Widget> _orderListItems(BuildContext context, BatchWithOrders data) {
    final theme = Theme.of(context);
    final valid = data.orders.where((o) => o.status.isValid);
    final invalid = data.orders.where((o) => !o.status.isValid).toList();
    return [
      if (data.orders.isEmpty)
        Text('Chưa có đơn nào. Bấm "Gom đơn" để thêm.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant))
      else ...[
        // Lọc nhanh: CHỈ ảnh hưởng danh sách đơn, không ảnh hưởng các bảng tổng bên dưới.
        Builder(
          builder: (context) {
            final counts = countBatchOrderFilters(data.orders.map((o) => o.status.code));
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in BatchOrderFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      child: Opacity(
                        // Chip 0 đơn hiện mờ (vẫn bấm được).
                        opacity: (counts[f] ?? 0) == 0 && _orderFilter != f ? 0.45 : 1,
                        child: ChoiceChip(
                          label: Text('${f.label} (${counts[f] ?? 0})'),
                          selected: _orderFilter == f,
                          onSelected: (_) => _setOrderFilter(f),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        ..._validOrderList(valid.where((o) => _orderFilter.matches(o.status.code)).toList()),
        if (invalid.any((o) => _orderFilter.matches(o.status.code))) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'Treo / Hủy – không tính vào tổng (${invalid.where((o) => _orderFilter.matches(o.status.code)).length})',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700),
            ),
          ),
          for (final o in invalid.where((o) => _orderFilter.matches(o.status.code)))
            _OrderTile(order: o, onRemove: () => _removeOrder(o), onToggleLate: () => _toggleLate(o)),
        ],
        if (!data.orders.any((o) => _orderFilter.matches(o.status.code)))
          Text(
            'Không có đơn "${_orderFilter.label}" trong đợt.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    ];
  }

  Widget _body(BuildContext context, BatchWithOrders data) {
    final theme = Theme.of(context);
    final batch = data.batch;
    final s = data.summary;
    final valid = data.orders.where((o) => o.status.isValid);
    final deliveryMode = batch.status == BatchStatus.delivering || batch.status == BatchStatus.completed;
    final cookingMode = batch.status == BatchStatus.cooking;
    final next = batch.status.next;
    final previous = batch.status.previous;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---- Thông tin + trạng thái (nền màu đợt) ----
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          decoration: BoxDecoration(color: batch.color.header, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      batch.name,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  BatchStatusChip(batch.status),
                ],
              ),
              const SizedBox(height: 8),
              InfoRow(icon: Icons.event, label: 'Ngày giao dự kiến', value: batch.expectedText ?? 'Chưa có'),
              InfoRow(icon: Icons.notes, label: 'Ghi chú', value: batch.note),
            ],
          ),
        ),
        if (batch.status == BatchStatus.completed) _profitSection(batch),
        const SizedBox(height: 12),
        if (next != null)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _changeStatus(data, next, back: false),
              icon: const Icon(Icons.arrow_forward),
              label: Text(nextStepLabel(batch.status)!),
            ),
          ),
        if (previous != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _changeStatus(data, previous, back: true),
              icon: const Icon(Icons.undo),
              label: Text('Lùi về "${previous.label}"'),
            ),
          ),
        // ---- Đi chợ (đợt chưa Hoàn thành, mọi chế độ) ----
        if (batch.status != BatchStatus.completed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => startShopping(context, batch),
                icon: const Icon(Icons.shopping_cart_outlined),
                label: const Text('Đi chợ'),
              ),
            ),
          ),

        // ---- Gửi tổng kết đợt (mọi trạng thái, bước 6.2) ----
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _shareSummary(data),
              icon: const Icon(Icons.summarize_outlined),
              label: const Text('Gửi tổng kết đợt'),
            ),
          ),
        ),

        // ---- Đơn trong đợt ----
        // Đợt "Đang giao" / "Hoàn thành": CHẾ ĐỘ GIAO BÁNH (bước 3.6d); trạng thái khác: danh sách đơn.
        if (deliveryMode) ...[
          if (batch.status.acceptsOrders)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _gather(batch),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Gom đơn'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _createOrder(batch),
                    icon: const Icon(Icons.add),
                    label: const Text('Tạo đơn trong đợt'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // Khóa cố định: giữ ô tìm / tab / thu-mở khi dữ liệu đổi (mục phía trên ẩn hiện).
          DeliveryBoardView(
            key: const ValueKey('delivery_board'),
            orders: data.orders,
            auth: widget.auth,
            readOnly: batch.status == BatchStatus.completed,
          ),
        ] else if (cookingMode) ...[
          // CHẾ ĐỘ NẤU BÁNH (bước 4.1): Bánh cần nấu + Đã nấu / Còn thiếu, lượt nấu; topping + nguyên
          // liệu thu gọn; danh sách đơn thu vào "Xem đơn hàng (N)"; ẩn thanh toán / giao hàng.
          if (batch.status.acceptsOrders)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _gather(batch),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Gom đơn'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _createOrder(batch),
                    icon: const Icon(Icons.add),
                    label: const Text('Tạo đơn trong đợt'),
                  ),
                ],
              ),
            ),
          ..._cookingInfo(context, data, showCooked: true, collapseExtras: true),
          CollapsibleSection(
            key: const ValueKey('cooking_orders'),
            icon: Icons.receipt_long_outlined,
            title: 'Xem đơn hàng',
            count: s.validOrders,
            children: _orderListItems(context, data),
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(
              'Đơn trong đợt (${s.validOrders})',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (batch.status.acceptsOrders)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _gather(batch),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Gom đơn'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _createOrder(batch),
                    icon: const Icon(Icons.add),
                    label: const Text('Tạo đơn trong đợt'),
                  ),
                ],
              ),
            ),
          if (!batch.status.acceptsOrders)
            Text('Đợt đã Hoàn thành, không gom thêm đơn.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          ..._orderListItems(context, data),
        ],

        // ---- Thông tin nấu: chế độ giao bánh → thu gọn "Xem thông tin nấu" ----
        if (deliveryMode)
          CollapsibleSection(
            key: const ValueKey('cooking_info'),
            icon: Icons.soup_kitchen_outlined,
            title: 'Xem thông tin nấu',
            children: _cookingInfo(
              context,
              data,
              showCooked: true,
              roundsReadOnly: batch.status == BatchStatus.completed,
            ),
          )
        else if (!cookingMode)
          ..._cookingInfo(context, data),

        // ---- Đi chợ (N phiếu) + nhắc còn thiếu ----
        ..._shoppingSection(context, batch),
        // ---- Chi phí khác (mọi trạng thái) ----
        _expenseSection(context, batch),
        // ---- Lời / lỗ (đợt chưa Hoàn thành: ở đây; Hoàn thành: trên cùng) ----
        if (batch.status != BatchStatus.completed) _profitSection(batch),
        // ---- Tổng tiền (ẩn ở chế độ nấu bánh) ----
        if (!cookingMode) ...[
          const SectionTitle('Tổng tiền đơn hợp lệ'),
          _MoneyRow('Đơn chính', s.mainRevenue),
          _MoneyRow('Đơn đặt thêm', s.lateRevenue, color: lateAdditionColor),
          const Divider(),
          _MoneyRow('Tổng', s.revenue, bold: true),
          // Thanh toán (chỉ đơn hợp lệ): Đã thu / Còn phải thu.
          Builder(
            builder: (context) {
              final paid = valid.fold(0, (sum, o) => sum + o.paidAmount);
              final due = valid.fold(0, (sum, o) => sum + o.amountDue);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MoneyRow('Đã thu', paid, color: Colors.green.shade800),
                  _MoneyRow('Còn phải thu', due, bold: true, color: due > 0 ? theme.colorScheme.error : null),
                ],
              );
            },
          ),
        ],

        // ---- Xóa ----
        const SizedBox(height: 32),
        if (data.orders.isEmpty)
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: () => _delete(batch),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa đợt'),
            ),
          )
        else
          Text(
            'Đợt còn ${data.orders.length} đơn (kể cả Treo / Hủy) nên không xóa được. '
            'Muốn xóa đợt thì bỏ hết đơn khỏi đợt trước.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

/// Một đơn trong đợt: nền CẢ DÒNG theo TRẠNG THÁI THANH TOÁN (lib/core/theme/payment_palette.dart –
/// Chưa trả xám nhạt, Đã cọc vàng nhạt, Đã trả đủ xanh lá nhạt, Trả dư đỏ nhạt), bên phải là số
/// tiền theo thanh toán ([_PaymentAmount]). Trạng thái ĐƠN chỉ là nhãn nhỏ (Mới không nhãn); đơn
/// Hủy chữ mờ + gạch ngang; đơn đặt thêm vạch cam dọc bên trái + nhãn cam. Bấm để mở đơn;
/// menu ⋮: Bỏ khỏi đợt, Đổi thành đơn chính / đơn đặt thêm.
class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order, required this.onRemove, required this.onToggleLate});

  final Order order;
  final VoidCallback onRemove;
  final VoidCallback onToggleLate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final late = order.isLateAddition;
    final cancelled = order.status == OrderStatus.cancelled;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: paymentRowColor(order.paymentStatus),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/orders/${order.id}'),
        child: Container(
          decoration: late
              ? BoxDecoration(
                  border: Border(left: BorderSide(color: lateAdditionColor, width: 5)),
                )
              : null,
          padding: EdgeInsets.fromLTRB(late ? 7 : 12, 8, 4, 8),
          child: DefaultTextStyle.merge(
            // Đơn Hủy: chữ mờ + gạch ngang.
            style: cancelled
                ? TextStyle(color: theme.colorScheme.onSurfaceVariant, decoration: TextDecoration.lineThrough)
                : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.customerName ?? '(khách đã bị xóa)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      OrderLabels(order: order, showBatch: false),
                      const SizedBox(height: 2),
                      Text(order.itemsText),
                      Text(order.dueText ?? 'Chưa hẹn ngày', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    PopupMenuButton<String>(
                      tooltip: 'Thêm',
                      onSelected: (v) => v == 'remove' ? onRemove() : onToggleLate(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'late',
                          child: Text(late ? 'Đổi thành đơn chính' : 'Đổi thành đơn đặt thêm'),
                        ),
                        const PopupMenuItem(value: 'remove', child: Text('Bỏ khỏi đợt')),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _PaymentAmount(total: order.total, paid: order.paidAmount),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Số tiền bên phải dòng theo thanh toán: Chưa trả → tổng đơn; Đã cọc → "Còn X đ" (đậm) + "đã cọc
/// Y đ"; Đã trả đủ → "✓ Đã trả đủ"; Trả dư → "Dư X đ".
class _PaymentAmount extends StatelessWidget {
  const _PaymentAmount({required this.total, required this.paid});

  final int total;
  final int paid;

  @override
  Widget build(BuildContext context) {
    final status = paymentStatusOf(total, paid);
    final ink = paymentInkColor(status);
    final strong = TextStyle(fontWeight: FontWeight.w800, color: ink);
    return switch (status) {
      PaymentStatus.unpaid => Text(formatVnd(total), style: strong),
      PaymentStatus.deposit => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('Còn ${formatVnd(amountRemaining(total, paid))}', style: strong),
          Text('đã cọc ${formatVnd(paid)}', style: TextStyle(fontSize: 12, color: ink)),
        ],
      ),
      PaymentStatus.paid => Text('✓ Đã trả đủ', style: strong),
      PaymentStatus.overpaid => Text('Dư ${formatVnd(-amountRemaining(total, paid))}', style: strong),
    };
  }
}

/// Bảng số lượng (bảng sọc dùng chung): tên | Chính | Thêm | Tổng.
class _SplitTable extends StatelessWidget {
  const _SplitTable({required this.firstHeader, required this.rows});

  final String firstHeader;
  final List<SplitCount> rows;

  @override
  Widget build(BuildContext context) {
    return StripedTable(
      columns: [
        StripedColumn(firstHeader),
        const StripedColumn('Chính', numeric: true, align: TextAlign.center),
        StripedColumn('Thêm', numeric: true, headerColor: lateAdditionColor, align: TextAlign.center),
        const StripedColumn('Tổng', numeric: true, align: TextAlign.center),
      ],
      rows: [
        for (final r in rows)
          [r.name, formatVnNumber(r.main), r.late == 0 ? '–' : formatVnNumber(r.late), formatVnNumber(r.total)],
      ],
      cellStyle: (_, col) => switch (col) {
        2 => TextStyle(color: lateAdditionColor),
        3 => const TextStyle(fontWeight: FontWeight.w700),
        _ => null,
      },
    );
  }
}

/// Nguyên liệu dự kiến cho các đơn hợp lệ (bộ tính lib/core/calc/recipe_calc.dart).
class _Requirements extends StatelessWidget {
  const _Requirements({required this.data, required this.orders});

  final CalcData data;
  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final o in orders)
        for (final i in o.items)
          CalcLine(
            i.productId,
            i.quantity,
            toppings: [for (final t in i.toppings) CalcToppingPortion(t.toppingId, t.portions)],
          ),
    ];
    if (lines.isEmpty) {
      return Text(
        'Chưa có đơn hợp lệ để tính.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }
    final result = calculateRequirements(data, lines: lines);
    // Bánh chưa có công thức → không tính được nguyên liệu của nó (báo, không bỏ qua im lặng).
    final noRecipe = <String>{
      for (final o in orders)
        for (final i in o.items)
          if ((data.productRecipes[i.productId] ?? const []).isEmpty) i.productName,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noRecipe.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'Bánh chưa có công thức: ${noRecipe.join(', ')} – nguyên liệu của các bánh này chưa được tính. '
              'Thêm công thức ở Menu & Cài đặt → Bánh.',
              style: TextStyle(color: Colors.orange.shade900),
            ),
          ),
        RequirementsView(result: result),
      ],
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.amount, {this.bold = false, this.color});

  final String label;
  final int amount;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = (bold ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyLarge)?.copyWith(
      fontWeight: bold ? FontWeight.w700 : null,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatVnd(amount), style: style),
        ],
      ),
    );
  }
}

/// Dòng nhóm "Tên khách – X đơn · Y bánh · Z đ" cho khách có ≥ 2 đơn trong đợt. Màu + số tiền theo
/// THANH TOÁN CỘNG DỒN của các đơn trong nhóm (nhóm chỉ gồm đơn hợp lệ).
class _CustomerGroupRow extends StatelessWidget {
  const _CustomerGroupRow({required this.orders, required this.expanded, required this.onTap});

  final List<Order> orders;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final items = orders.fold(0, (n, o) => n + o.itemCount);
    final total = orders.fold(0, (n, o) => n + o.total);
    final late = orders.where((o) => o.isLateAddition).length;
    final paid = orders.fold(0, (n, o) => n + o.paidAmount);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: paymentRowColor(paymentStatusOf(total, paid)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: late > 0
              ? BoxDecoration(
                  border: Border(left: BorderSide(color: lateAdditionColor, width: 5)),
                )
              : null,
          padding: EdgeInsets.fromLTRB(late > 0 ? 7 : 12, 12, 12, 12),
          child: Row(
            children: [
              Icon(expanded ? Icons.expand_less : Icons.expand_more),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${orders.first.customerName ?? '(khách đã bị xóa)'} – ${orders.length} đơn',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text('$items bánh'),
                    if (late > 0) ...[
                      const SizedBox(height: 4),
                      LateAdditionChip(label: late == orders.length ? 'Đơn đặt thêm' : '$late đơn đặt thêm'),
                    ],
                  ],
                ),
              ),
              _PaymentAmount(total: total, paid: paid),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bảng "Bánh cần nấu" có cột Đã nấu / Còn thiếu (chế độ nấu bánh, bước 4.1): tên | Chính | Thêm |
/// Tổng | Đã nấu | Còn thiếu. Còn thiếu âm → "Dư N" màu xanh. Cột số chia theo tỷ lệ (chữ tự xuống
/// dòng) để không tràn ở 390px, chữ 130%.
class _CookingTable extends StatelessWidget {
  const _CookingTable({required this.rows});

  final List<CookingRow> rows;

  @override
  Widget build(BuildContext context) {
    final surplus = Colors.green.shade800;
    return StripedTable(
      columns: [
        const StripedColumn('Bánh', flex: 4),
        const StripedColumn('Chính', numeric: true, flex: 2, align: TextAlign.center),
        StripedColumn('Thêm', numeric: true, flex: 2, headerColor: lateAdditionColor, align: TextAlign.center),
        const StripedColumn('Tổng', numeric: true, flex: 2, align: TextAlign.center),
        const StripedColumn('Đã nấu', numeric: true, flex: 2, align: TextAlign.center),
        const StripedColumn('Còn thiếu', numeric: true, flex: 3, align: TextAlign.center),
      ],
      rows: [
        for (final r in rows)
          [
            r.name,
            formatVnNumber(r.main),
            r.late == 0 ? '–' : formatVnNumber(r.late),
            formatVnNumber(r.total),
            formatVnNumber(r.cooked),
            r.isSurplus ? 'Dư ${formatVnNumber(-r.missing)}' : formatVnNumber(r.missing),
          ],
      ],
      cellStyle: (row, col) => switch (col) {
        2 => TextStyle(color: lateAdditionColor),
        3 => const TextStyle(fontWeight: FontWeight.w700),
        5 =>
          rows[row].isSurplus
              ? TextStyle(color: surplus, fontWeight: FontWeight.w700)
              : TextStyle(fontWeight: FontWeight.w800, color: rows[row].missing > 0 ? null : surplus),
        _ => null,
      },
    );
  }
}
