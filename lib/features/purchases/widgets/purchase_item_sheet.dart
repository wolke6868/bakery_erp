import 'package:flutter/material.dart';

import '../../../core/calc/purchase_calc.dart';
import '../../../core/calc/recipe_calc.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../data/purchase_repository.dart';
import '../models/purchase.dart';

/// Bảng nhập 1 món khi đi chợ (bước 5.1): số lượng theo ĐƠN VỊ MUA (điền sẵn gợi ý), tổng tiền,
/// dòng tính sẵn "≈ đơn giá / đơn vị". Chữ to, nút ≥ 48px (dùng 1 tay ngoài chợ).
/// - Món chưa mua trong phiếu: nhập mới.
/// - Món ĐÃ mua (bấm lại dòng): sửa (thay số) / xóa / "Mua thêm" (cộng dồn).
/// - Chọn từ "Thêm món ngoài danh sách" mà món đó đã có dòng: hỏi "Cộng thêm" hay "Thay số cũ".
/// Trả về true nếu đã lưu / xóa.
Future<bool?> showPurchaseItemSheet(
  BuildContext context, {
  required String purchaseId,
  required CalcIngredient ingredient,
  PurchaseItem? existing,
  int suggested = 0,
  bool askMerge = false,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _PurchaseItemSheet(
    purchaseId: purchaseId,
    ingredient: ingredient,
    existing: existing,
    suggested: suggested,
    askMerge: askMerge,
  ),
);

class _PurchaseItemSheet extends StatefulWidget {
  const _PurchaseItemSheet({
    required this.purchaseId,
    required this.ingredient,
    required this.existing,
    required this.suggested,
    required this.askMerge,
  });

  final String purchaseId;
  final CalcIngredient ingredient;
  final PurchaseItem? existing;
  final int suggested;
  final bool askMerge;

  @override
  State<_PurchaseItemSheet> createState() => _PurchaseItemSheetState();
}

class _PurchaseItemSheetState extends State<_PurchaseItemSheet> {
  static const _repo = PurchaseRepository();

  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController();
  final _price = TextEditingController();
  bool _saving = false;
  String? _error;

  /// Sửa dòng đã mua (thay số) – false khi đang "Mua thêm" / nhập mới.
  late bool _editing = widget.existing != null && !widget.askMerge;

  String get _unit => widget.ingredient.purchaseUnit ?? widget.ingredient.baseUnit;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (_editing && e != null) {
      _qty.text = formatVnNumber(e.quantity);
      _price.text = formatVnNumber(e.totalPrice, maxDecimals: 0);
    } else if (widget.suggested > 0) {
      _qty.text = formatVnNumber(widget.suggested);
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await commitTyping();
    if (!mounted || _saving || !_formKey.currentState!.validate()) return;
    final qty = parseVnNumber(_qty.text) ?? 0;
    final price = parseVnd(_price.text) ?? 0;
    var add = !_editing && widget.existing != null;
    if (widget.askMerge && widget.existing != null) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Đã mua ${widget.ingredient.name} trong phiếu này'),
          content: Text(
            'Đã có: ${formatVnNumber(widget.existing!.quantity)} $_unit · ${formatVnd(widget.existing!.totalPrice)}.\n\n'
            'Cộng thêm ${formatVnNumber(qty)} $_unit · ${formatVnd(price)} vào dòng cũ, hay thay số cũ?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Không')),
            OutlinedButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Thay số cũ')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Cộng thêm')),
          ],
        ),
      );
      if (choice == null) return;
      add = choice;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.saveItem(
        purchaseId: widget.purchaseId,
        ingredientId: widget.ingredient.id,
        quantity: qty,
        totalPrice: price,
        addToExisting: add,
      );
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
      title: 'Xóa món đã mua?',
      message: 'Xóa ${widget.ingredient.name}: ${formatVnNumber(e.quantity)} $_unit · ${formatVnd(e.totalPrice)}.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    await _repo.deleteItem(e.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qty = parseVnNumber(_qty.text) ?? 0;
    final price = parseVnd(_price.text) ?? 0;
    final unitPriceValue = unitPrice(price, qty);
    final e = widget.existing;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.ingredient.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              if (e != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _editing
                        ? 'Sửa món đã mua (thay số cũ)'
                        : 'Đã mua ${formatVnNumber(e.quantity)} $_unit · ${formatVnd(e.totalPrice)} – nhập phần MUA THÊM',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 16),
              VnNumberField(
                controller: _qty,
                kind: VnNumberKind.decimal,
                labelText: 'Số lượng ($_unit) *',
                unitLabel: _unit,
                autofocus: _qty.text.isEmpty,
                onChanged: (_) => setState(() {}),
                validator: (v) => (parseVnNumber(v ?? '') ?? 0) > 0 ? null : 'Nhập số lượng lớn hơn 0',
              ),
              formGap,
              VnNumberField(
                controller: _price,
                kind: VnNumberKind.money,
                labelText: 'Tổng tiền *',
                autofocus: _qty.text.isNotEmpty && _price.text.isEmpty,
                onChanged: (_) => setState(() {}),
                validator: (v) => validateVnd(v),
              ),
              const SizedBox(height: 8),
              Text(
                unitPriceValue == null ? '≈ – đ/$_unit' : '≈ ${formatVnd(unitPriceValue.round())}/$_unit',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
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
              if (_editing && e != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _editing = false;
                                _qty.clear();
                                _price.clear();
                              }),
                        icon: const Icon(Icons.add),
                        label: const Text('Mua thêm'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                        onPressed: _saving ? null : _delete,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Xóa'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
