import 'package:flutter/material.dart';

import '../../../core/calc/batch_calc.dart';
import '../../../core/calc/expense_calc.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/quick_pick_field.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../data/batch_repository.dart';
import '../data/expense_repository.dart';
import '../models/batch.dart';

const _repo = ExpenseRepository();

/// Thêm / sửa 1 chi phí khác của đợt (bước 5.2): tên (chọn nhanh hoặc gõ) + số tiền > 0.
/// Sửa ([existing]) có thêm nút Xóa (có xác nhận). Trả về true nếu đã lưu / xóa.
Future<bool?> showExpenseSheet(BuildContext context, {required Batch batch, BatchExpense? existing}) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _ExpenseSheet(batch: batch, existing: existing),
    );

/// "Chia cho nhiều đợt": tên + tổng tiền, chọn các đợt (mặc định đợt đang mở, chọn được cả đợt
/// Hoàn thành), xem trước phần mỗi đợt (chia theo số bánh hợp lệ – splitExpenseByItems).
Future<bool?> showSplitExpenseSheet(BuildContext context, {required Batch batch}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _SplitExpenseSheet(batch: batch),
);

/// Ô tên chi phí (gõ tay, luôn ở trên cùng) + nút chọn nhanh bên dưới (mặc định + tên cửa hàng đã
/// dùng) + "Khác…" – dùng QuickPickField chung.
Widget _nameField({
  required TextEditingController controller,
  required List<String>? names,
  required VoidCallback onChanged,
  required bool autofocus,
}) => QuickPickField(
  controller: controller,
  label: 'Tên chi phí *',
  hintText: 'Gõ tên chi phí, hoặc chọn nhanh bên dưới',
  options: names ?? defaultExpenseNames,
  autofocus: autofocus,
  textCapitalization: TextCapitalization.sentences,
  onChanged: onChanged,
  validator: (v) => (v ?? '').trim().isEmpty ? 'Gõ tên chi phí hoặc chọn nhanh' : null,
);

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({required this.batch, required this.existing});

  final Batch batch;
  final BatchExpense? existing;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : formatVnNumber(widget.existing!.amount, maxDecimals: 0),
  );
  List<String>? _names;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repo.quickNames(widget.batch.storeId).then((n) {
      if (mounted) setState(() => _names = n);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await commitTyping();
    if (!mounted || _saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final amount = parseVnd(_amount.text) ?? 0;
      final e = widget.existing;
      if (e == null) {
        await _repo.insert(storeId: widget.batch.storeId, batchId: widget.batch.id, name: _name.text, amount: amount);
      } else {
        await _repo.update(e.id, name: _name.text, amount: amount);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final e = widget.existing!;
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa chi phí?',
      message: 'Xóa "${e.name}" · ${formatVnd(e.amount)} khỏi đợt ${widget.batch.name}.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    await _repo.delete(e.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editing ? 'Sửa chi phí' : 'Thêm chi phí',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text('Đợt ${widget.batch.name}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              _nameField(
                controller: _name,
                names: _names,
                onChanged: () => setState(() {}),
                autofocus: widget.existing == null,
              ),
              formGap,
              VnNumberField(
                controller: _amount,
                kind: VnNumberKind.money,
                labelText: 'Số tiền *',
                onChanged: (_) => setState(() {}),
                validator: (v) => validateVnd(v),
              ),
              if (_error != null) ...[formGap, Text(_error!, style: TextStyle(color: theme.colorScheme.error))],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(_saving ? 'Đang lưu…' : 'Lưu'),
                ),
              ),
              if (editing) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                    onPressed: _saving ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xóa chi phí'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SplitExpenseSheet extends StatefulWidget {
  const _SplitExpenseSheet({required this.batch});

  final Batch batch;

  @override
  State<_SplitExpenseSheet> createState() => _SplitExpenseSheetState();
}

class _SplitExpenseSheetState extends State<_SplitExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _total = TextEditingController();
  List<String>? _names;

  /// Mọi đợt của cửa hàng: đợt đang mở đứng đầu, rồi đợt chưa Hoàn thành, rồi đợt Hoàn thành.
  List<BatchWithOrders>? _batches;
  late final Set<String> _selected = {widget.batch.id};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final storeId = widget.batch.storeId;
    _repo.quickNames(storeId).then((n) {
      if (mounted) setState(() => _names = n);
    });
    const BatchRepository().loadAll(storeId).then((all) {
      int rank(BatchWithOrders b) => b.batch.id == widget.batch.id
          ? 0
          : b.batch.status == BatchStatus.completed
          ? 2
          : 1;
      final sorted = [...all]..sort((a, b) => rank(a).compareTo(rank(b)));
      if (mounted) setState(() => _batches = sorted);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _total.dispose();
    super.dispose();
  }

  /// Đợt đã chọn, giữ thứ tự hiển thị.
  List<BatchWithOrders> get _chosen => [
    for (final b in _batches ?? const <BatchWithOrders>[])
      if (_selected.contains(b.batch.id)) b,
  ];

  Map<String, int> _shares(int total) {
    final chosen = _chosen;
    final items = {for (final b in chosen) b.batch.id: b.summary.totalItems};
    return splitExpenseByItems(total, [for (final b in chosen) b.batch.id], (id) => items[id] ?? 0);
  }

  Future<void> _save() async {
    await commitTyping();
    if (!mounted || _saving || !_formKey.currentState!.validate() || _selected.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.insertSplit(
        storeId: widget.batch.storeId,
        name: _name.text,
        shares: _shares(parseVnd(_total.text) ?? 0),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = parseVnd(_total.text) ?? 0;
    final chosen = _chosen;
    final shares = _shares(total);
    final allZero = chosen.every((b) => b.summary.totalItems == 0);
    final previewName = splitExpenseName(_name.text.trim().isEmpty ? 'Chi phí' : _name.text, chosen.length);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Chia cho nhiều đợt', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(
                'Tổng tiền chia theo số bánh (đơn hợp lệ) của mỗi đợt.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              _nameField(controller: _name, names: _names, onChanged: () => setState(() {}), autofocus: true),
              formGap,
              VnNumberField(
                controller: _total,
                kind: VnNumberKind.money,
                labelText: 'Tổng tiền *',
                onChanged: (_) => setState(() {}),
                validator: (v) => validateVnd(v),
              ),
              const SizedBox(height: 16),
              Text('Chọn các đợt', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (_batches == null)
                const LinearProgressIndicator()
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in _batches!)
                      FilterChip(
                        avatar: Icon(Icons.bakery_dining, size: 18, color: b.batch.color.ink),
                        label: Text(
                          b.batch.name,
                          style: TextStyle(color: b.batch.color.ink, fontWeight: FontWeight.w700),
                        ),
                        backgroundColor: b.batch.color.row,
                        selectedColor: b.batch.color.header,
                        checkmarkColor: b.batch.color.ink,
                        selected: _selected.contains(b.batch.id),
                        onSelected: (v) => setState(() => v ? _selected.add(b.batch.id) : _selected.remove(b.batch.id)),
                      ),
                  ],
                ),
              if (chosen.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Xem trước', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text('Mỗi đợt 1 dòng "$previewName"', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                if (allZero && chosen.length > 1)
                  Text(
                    'Các đợt chưa có bánh nào → chia đều.',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                const SizedBox(height: 4),
                for (final b in chosen)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.batch.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                '${b.summary.totalItems} bánh',
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatVnd(shares[b.batch.id] ?? 0),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
              ],
              if (_error != null) ...[formGap, Text(_error!, style: TextStyle(color: theme.colorScheme.error))],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving || _selected.isEmpty ? null : _save,
                  icon: const Icon(Icons.call_split),
                  label: Text(
                    _selected.isEmpty
                        ? 'Chọn ít nhất 1 đợt'
                        : _saving
                        ? 'Đang lưu…'
                        : 'Lưu cho ${_selected.length} đợt',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
