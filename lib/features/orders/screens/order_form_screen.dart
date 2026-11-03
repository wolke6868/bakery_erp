import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/utils/phone.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_list.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../../../core/calc/batch_calc.dart';
import '../../auth/data/auth_repository.dart';
import '../../batches/data/batch_repository.dart';
import '../../batches/models/batch.dart';
import '../../batches/widgets/batch_chips.dart';
import '../../products/models/product.dart';
import '../../stores/data/store_session.dart';
import '../data/order_repository.dart';
import '../data/order_routes.dart';
import '../models/order.dart';
import '../models/order_draft.dart';
import '../widgets/customer_picker.dart';
import '../widgets/due_date_section.dart';
import '../widgets/existing_orders_dialog.dart';
import 'order_line_editor.dart';

/// Tạo đơn mới ([orderId] = null) hoặc sửa đơn có sẵn.
/// Đơn Đã giao / Hủy chỉ xem (không mở được màn sửa).
class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, required this.session, required this.auth, this.orderId, this.presetBatchId});

  final StoreSession session;
  final AuthRepository auth;
  final String? orderId;

  /// Đợt chọn sẵn (tham số chung `?batch=<id>`, ví dụ mở từ chi tiết đợt / Gom đơn).
  /// Chỉ áp dụng cho đơn CHƯA gán đợt ([resolvePresetBatch]). Có tham số này thì lưu xong
  /// quay về đúng màn đã mở (trả về id đơn) thay vì mở chi tiết đơn.
  final String? presetBatchId;

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  static const _repo = OrderRepository();

  OrderDraft? _draft;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final _address = TextEditingController();
  final _shipper = TextEditingController();
  final _note = TextEditingController();

  /// Đợt chọn được (chưa Hoàn thành) + đợt hiện tại của đơn (có thể đã Hoàn thành).
  List<Batch> _batches = const [];

  bool get _isEdit => widget.orderId != null;
  String? get _storeId => widget.session.current?.storeId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final draft = _isEdit ? await _repo.loadDraft(widget.orderId!) : OrderDraft();
    final storeId = _storeId;
    if (storeId != null) {
      const batchRepo = BatchRepository();
      final batches = await batchRepo.loadOpen(storeId);
      final currentId = draft?.batchId;
      if (currentId != null && !batches.any((b) => b.id == currentId)) {
        if (await batchRepo.loadBatch(currentId) case final b?) batches.add(b);
      }
      _batches = batches;
      if (draft != null && widget.presetBatchId != null) {
        draft.batchId = resolvePresetBatch(
          current: draft.batchId,
          preset: widget.presetBatchId,
          presetStatus: _batchOf(widget.presetBatchId)?.status,
        );
      }
    }
    if (draft != null) {
      _address.text = draft.address;
      _shipper.text = draft.shipper;
      _note.text = draft.note;
    }
    if (mounted) {
      setState(() {
        _draft = draft;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _shipper.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _chooseCustomer(OrderDraft draft) async {
    final storeId = _storeId;
    if (storeId == null) return;
    final picked = await pickCustomer(context, storeId);
    if (picked == null) return;
    setState(() {
      final oldAddress = draft.customer?.address ?? '';
      draft.customer = picked;
      // Địa chỉ giao tự điền từ khách (nếu chưa nhập, hoặc đang là địa chỉ của khách cũ).
      if (_address.text.trim().isEmpty || _address.text.trim() == oldAddress.trim()) {
        _address.text = picked.address ?? '';
      }
      _error = null;
    });
    if (!_isEdit) await _suggestExistingOrders(storeId, picked, draft);
  }

  /// Tạo đơn mới cho khách đang có đơn chưa giao → gợi ý "Thêm vào đơn cũ" / "Tạo đơn mới"
  /// (KHÔNG gộp dữ liệu đơn). Không hiện khi đang sửa đơn.
  Future<void> _suggestExistingOrders(String storeId, DraftCustomer customer, OrderDraft draft) async {
    final pending = await _repo.loadPendingForCustomer(storeId, customer.id);
    if (pending.isEmpty || !mounted) return;
    final choice = await showExistingOrdersDialog(
      context,
      customerName: customer.name,
      orders: pending,
      hasDraftLines: draft.lines.isNotEmpty,
    );
    final orderId = choice?.orderId;
    if (orderId != null && mounted) {
      // Mở từ đợt: đơn cũ CHƯA gán đợt sẽ được chọn sẵn đợt này; đơn đã thuộc đợt khác giữ nguyên.
      context.pushReplacement(orderFormLocation(orderId: orderId, batchId: widget.presetBatchId));
    }
  }

  Batch? _batchOf(String? id) {
    for (final b in _batches) {
      if (b.id == id) return b;
    }
    return null;
  }

  Future<void> _chooseBatch(OrderDraft draft) async {
    const none = _BatchChoice(null);
    final choices = [
      none,
      for (final b in _batches)
        if (b.status.acceptsOrders) _BatchChoice(b),
    ];
    final picked = await showPickerSheet<_BatchChoice>(
      context,
      title: 'Chọn đợt bánh',
      items: choices,
      nameOf: (c) => c.batch?.name ?? 'Chưa gán đợt',
      subtitleOf: (c) {
        final b = c.batch;
        if (b == null) return 'Gom vào đợt sau';
        return [b.status.label, ?b.expectedText].join(' · ');
      },
      groupOf: (c) => c.batch == null ? 'Không gán' : 'Đợt chưa hoàn thành',
      groupOrder: const ['Không gán', 'Đợt chưa hoàn thành'],
      searchHint: 'Tìm đợt (không cần dấu)',
      emptyText: 'Chưa có đợt nào. Tạo đợt ở tab Đợt bánh.',
    );
    final choice = picked?.item;
    if (choice == null) return;
    setState(() => draft.batchId = choice.batch?.id);
  }

  Widget _batchCard(OrderDraft draft, ThemeData theme) {
    final batch = _batchOf(draft.batchId);
    final changed = draft.batchId != draft.originalBatchId;
    final willBeLate = changed && batch != null && batch.status.acceptsOrders && lateAdditionFor(batch.status);
    // Trạng thái đơn đi theo đợt (3.6b): vào đợt Đang giao → Chờ giao; rời đợt → Chờ giao về Mới.
    final current = draft.status.code;
    final nextStatus = !changed || (draft.batchId != null && batch == null)
        ? current
        : statusWhenBatchChanged(current, hadBatch: draft.originalBatchId != null, newBatchStatus: batch?.status);
    final statusChanges = nextStatus != current;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 56,
        leading: Icon(Icons.bakery_dining, color: theme.colorScheme.primary),
        title: Text(
          draft.batchId == null ? 'Chưa gán đợt' : (batch?.name ?? '(đợt không còn)'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: batch == null && !statusChanges
            ? null
            : Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (batch != null) Text(batch.status.label),
                  if (willBeLate) const LateAdditionChip(label: 'Sẽ là Đơn đặt thêm'),
                  if (statusChanges)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        'Đơn sẽ chuyển "${OrderStatus.fromCode(nextStatus).label}"',
                        style: TextStyle(fontSize: 12, color: Colors.brown.shade900, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
        trailing: Text('Đổi', style: TextStyle(color: theme.colorScheme.primary)),
        onTap: () => _chooseBatch(draft),
      ),
    );
  }

  Future<void> _addLine(OrderDraft draft) async {
    final storeId = _storeId;
    if (storeId == null) return;
    final rows = await appDb.getAll('SELECT * FROM products WHERE store_id = ? AND is_active = 1', [storeId]);
    final products = rows.map(Product.fromRow).toList();
    if (!mounted) return;
    final picked = await showPickerSheet<Product>(
      context,
      title: 'Chọn bánh',
      items: products,
      nameOf: (p) => p.name,
      subtitleOf: (p) => p.priceText,
      searchHint: 'Tìm bánh (không cần dấu)',
      emptyText: 'Không có bánh đang bán. Thêm bánh ở Menu & Cài đặt → Bánh.',
    );
    final p = picked?.item;
    if (p == null || !mounted) return;
    final result = await showOrderLineEditor(
      context,
      storeId: storeId,
      line: LineDraft(productId: p.id, productName: p.name, listPrice: p.price, unitPrice: p.price),
    );
    if (result?.line case final line?) {
      setState(() {
        draft.lines.add(line);
        _error = null;
      });
    }
  }

  Future<void> _editLine(OrderDraft draft, int index) async {
    final storeId = _storeId;
    if (storeId == null) return;
    final result = await showOrderLineEditor(context, storeId: storeId, line: draft.lines[index], canDelete: true);
    if (result == null) return;
    setState(() {
      if (result.delete) {
        draft.lines.removeAt(index);
      } else {
        draft.lines[index] = result.line!;
      }
    });
  }

  Future<void> _save(OrderDraft draft) async {
    await commitTyping();
    final storeId = _storeId;
    final userId = widget.auth.userId;
    if (_saving || storeId == null || userId == null) return;
    if (draft.customer == null) {
      setState(() => _error = 'Hãy chọn khách cho đơn.');
      return;
    }
    if (draft.lines.isEmpty) {
      setState(() => _error = 'Đơn phải có ít nhất 1 dòng bánh.');
      return;
    }
    draft
      ..address = _address.text
      ..shipper = _shipper.text
      ..note = _note.text;
    // Sửa đơn làm tổng mới thấp hơn số đã trả → cảnh báo (vẫn cho lưu, sẽ thành "Trả dư").
    if (_isEdit) {
      final paid = (await _repo.loadOne(draft.id!))?.paidAmount ?? 0;
      if (!mounted) return;
      if (draft.total < paid) {
        final ok = await showConfirmDialog(
          context,
          title: 'Tổng mới thấp hơn số đã trả',
          message:
              'Tổng đơn mới ${formatVnd(draft.total)} nhưng khách đã trả ${formatVnd(paid)}.\n\n'
              'Lưu xong đơn sẽ ở trạng thái "Trả dư ${formatVnd(paid - draft.total)}" – hoàn tiền ngoài app '
              'rồi sửa lại lần trả. Vẫn lưu?',
          confirmLabel: 'Vẫn lưu',
        );
        if (!ok) return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await _repo.save(draft, storeId: storeId, userId: userId, userName: widget.auth.displayName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_isEdit ? 'Đã lưu đơn' : 'Đã tạo đơn')));
      if (widget.presetBatchId != null) {
        // Mở từ đợt (chi tiết đợt / Gom đơn) → quay về đúng màn đó.
        context.pop(id);
      } else if (_isEdit) {
        context.pop();
      } else {
        context.pushReplacement('/orders/$id');
      }
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (draft == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const CatalogEmptyState(icon: Icons.receipt_long, message: 'Không tìm thấy đơn này.'),
      );
    }
    if (!draft.status.editable) {
      return Scaffold(
        appBar: AppBar(title: Text(draft.code ?? 'Đơn hàng')),
        body: CatalogEmptyState(
          icon: Icons.lock_outline,
          message: 'Đơn "${draft.status.label}" chỉ được xem, không sửa được.',
        ),
      );
    }
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Sửa đơn ${draft.code ?? ''}' : 'Tạo đơn')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _customerCard(draft, theme),
                    const SectionTitle('Hình thức nhận'),
                    SegmentedButton<DeliveryMethod>(
                      segments: [
                        for (final m in DeliveryMethod.values)
                          ButtonSegment(
                            value: m,
                            label: Text(m.label),
                            icon: Icon(m == DeliveryMethod.delivery ? Icons.local_shipping : Icons.storefront),
                          ),
                      ],
                      selected: {draft.method},
                      onSelectionChanged: (s) => setState(() {
                        draft.method = s.first;
                        if (draft.method == DeliveryMethod.delivery && _address.text.trim().isEmpty) {
                          _address.text = draft.customer?.address ?? '';
                        }
                      }),
                    ),
                    if (draft.method == DeliveryMethod.delivery) ...[
                      formGap,
                      TextFormField(
                        controller: _address,
                        decoration: const InputDecoration(
                          labelText: 'Địa chỉ giao',
                          helperText: 'Tự điền từ khách, sửa được cho riêng đơn này',
                        ),
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 3,
                      ),
                      formGap,
                      TextFormField(
                        controller: _shipper,
                        decoration: const InputDecoration(labelText: 'Người giao (không bắt buộc)'),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ],
                    const SectionTitle('Ngày hẹn'),
                    DueDateSection(
                      date: draft.dueDate,
                      time: draft.dueTime,
                      onChanged: (date, time) => setState(() {
                        draft.dueDate = date;
                        draft.dueTime = date == null ? null : time;
                      }),
                    ),
                    const SectionTitle('Đợt bánh'),
                    _batchCard(draft, theme),
                    const SectionTitle('Bánh'),
                    for (var i = 0; i < draft.lines.length; i++) _lineCard(draft, i, theme),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _addLine(draft),
                        icon: const Icon(Icons.add),
                        label: const Text('Thêm bánh'),
                      ),
                    ),
                    formGap,
                    TextFormField(
                      controller: _note,
                      decoration: const InputDecoration(labelText: 'Ghi chú đơn'),
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 2,
                      maxLines: 5,
                    ),
                    if (_error != null) ...[formGap, ErrorText(_error!)],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _bottomBar(draft, theme),
    );
  }

  Widget _customerCard(OrderDraft draft, ThemeData theme) {
    final c = draft.customer;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 64,
        leading: Icon(Icons.person, color: theme.colorScheme.primary),
        title: Text(
          c == null ? 'Chọn khách *' : c.name,
          style: TextStyle(fontWeight: FontWeight.w700, color: c == null ? theme.colorScheme.primary : null),
        ),
        subtitle: c == null
            ? const Text('Tìm theo tên / SĐT hoặc tạo nhanh khách mới')
            : Text(
                [
                  if (c.phone != null && c.phone!.isNotEmpty) formatVnPhone(c.phone),
                  c.address ?? '',
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
        trailing: Text(c == null ? 'Chọn' : 'Đổi', style: TextStyle(color: theme.colorScheme.primary)),
        onTap: () => _chooseCustomer(draft),
      ),
    );
  }

  Widget _lineCard(OrderDraft draft, int index, ThemeData theme) {
    final line = draft.lines[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _editLine(draft, index),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${line.quantity} × ${line.productName}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  Text(formatVnd(line.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${formatVnd(line.unitPrice)} / cái'),
                  if (line.isCustomPrice) const WarningChip('Giá riêng'),
                  if (!line.productActive) const WarningChip('Bánh đã ngừng bán'),
                ],
              ),
              for (final t in line.toppings)
                Text(
                  '+ ${t.name} × ${t.portions} phần (${formatVnd(t.unitPrice)}/phần)'
                  '${t.active ? '' : ' – đã ngừng dùng'}',
                  style: theme.textTheme.bodySmall,
                ),
              if (line.note.isNotEmpty)
                Text('Ghi chú: ${line.note}', style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(OrderDraft draft, ThemeData theme) {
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
                'Tổng: ${formatVnd(draft.total)}',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(draft),
              icon: const Icon(Icons.check),
              label: Text(_saving ? 'Đang lưu…' : 'Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dòng báo lỗi đỏ dưới form.
class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.errorContainer, borderRadius: BorderRadius.circular(12)),
      child: Text(message, style: TextStyle(color: colors.onErrorContainer)),
    );
  }
}

/// Lựa chọn trong bảng chọn Đợt: một đợt, hoặc "Chưa gán đợt" ([batch] = null).
class _BatchChoice {
  const _BatchChoice(this.batch);
  final Batch? batch;
}
