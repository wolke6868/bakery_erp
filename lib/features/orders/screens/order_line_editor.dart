import 'package:flutter/material.dart';

import '../../../core/calc/order_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_list.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../../toppings/models/topping.dart';
import '../models/order_draft.dart';
import '../widgets/int_stepper.dart';

/// Kết quả màn sửa dòng: dòng đã sửa, hoặc xóa dòng.
class LineEditResult {
  const LineEditResult.save(LineDraft this.line) : delete = false;
  const LineEditResult.delete()
      : line = null,
        delete = true;

  final LineDraft? line;
  final bool delete;
}

/// Mở màn sửa 1 dòng bánh. [canDelete] = dòng đã có trong đơn (hiện nút Xóa dòng).
Future<LineEditResult?> showOrderLineEditor(
  BuildContext context, {
  required String storeId,
  required LineDraft line,
  bool canDelete = false,
}) =>
    Navigator.of(context).push<LineEditResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => OrderLineEditor(storeId: storeId, line: line.copy(), canDelete: canDelete),
      ),
    );

/// Sửa 1 dòng bánh: số lượng, giá 1 cái (sửa được → "Giá riêng"), ghi chú, topping.
class OrderLineEditor extends StatefulWidget {
  const OrderLineEditor({super.key, required this.storeId, required this.line, this.canDelete = false});

  final String storeId;

  /// Bản sao để sửa (chỉ trả về khi bấm Xong).
  final LineDraft line;
  final bool canDelete;

  @override
  State<OrderLineEditor> createState() => _OrderLineEditorState();
}

class _OrderLineEditorState extends State<OrderLineEditor> {
  final _formKey = GlobalKey<FormState>();
  late final LineDraft _line = widget.line;
  late final _price = TextEditingController(text: formatVnNumber(_line.unitPrice, maxDecimals: 0));
  late final _note = TextEditingController(text: _line.note);

  @override
  void dispose() {
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    await commitTyping();
    if (!mounted || !_formKey.currentState!.validate()) return;
    _line
      ..unitPrice = parseVnd(_price.text) ?? _line.unitPrice
      ..note = _note.text.trim();
    Navigator.of(context).pop(LineEditResult.save(_line));
  }

  Future<void> _addTopping() async {
    final rows = await appDb.getAll(
      'SELECT * FROM toppings WHERE store_id = ? AND is_active = 1',
      [widget.storeId],
    );
    final chosen = {for (final t in _line.toppings) t.toppingId};
    final toppings = rows.map(Topping.fromRow).where((t) => !chosen.contains(t.id)).toList();
    if (!mounted) return;
    final picked = await showPickerSheet<Topping>(
      context,
      title: 'Chọn topping',
      items: toppings,
      nameOf: (t) => t.name,
      subtitleOf: (t) => '${t.priceText} / phần',
      searchHint: 'Tìm topping (không cần dấu)',
      emptyText: 'Không còn topping nào đang dùng.',
    );
    final t = picked?.item;
    if (t == null) return;
    setState(() => _line.toppings.add(ToppingDraft(toppingId: t.id, name: t.name, unitPrice: t.price)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Tiền dòng tính theo giá đang gõ (bộ tính order_calc).
    final price = parseVnd(_price.text) ?? 0;
    final charge = OrderLineCharge(
      quantity: _line.quantity,
      unitPrice: price,
      toppings: [for (final t in _line.toppings) ToppingCharge(t.unitPrice, t.portions)],
    );
    final custom = _line.listPrice != null && price != _line.listPrice;

    return Scaffold(
      appBar: AppBar(title: Text(_line.productName)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!_line.productActive) ...[
                const Align(alignment: Alignment.centerLeft, child: WarningChip('Bánh này đã ngừng bán')),
                const SizedBox(height: 12),
              ],
              Text('Số lượng', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: IntStepper(
                  value: _line.quantity,
                  suffix: 'cái',
                  onChanged: (v) => setState(() => _line.quantity = v),
                ),
              ),
              formGap,
              VnNumberField(
                controller: _price,
                kind: VnNumberKind.money,
                labelText: 'Giá 1 cái *',
                helperText: _line.listPrice == null
                    ? 'Bánh không còn trong bảng giá'
                    : 'Bảng giá: ${formatVnd(_line.listPrice!)}',
                onChanged: (_) => setState(() {}),
                validator: (v) => validateVnd(v),
              ),
              if (custom)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      const WarningChip('Giá riêng'),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setState(
                          () => _price.text = formatVnNumber(_line.listPrice!, maxDecimals: 0),
                        ),
                        child: const Text('Dùng giá bảng giá'),
                      ),
                    ],
                  ),
                ),
              formGap,
              TextFormField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Ghi chú riêng cho dòng này'),
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
              ),
              const SectionTitle('Topping (cho mỗi bánh)'),
              if (_line.toppings.isEmpty)
                Text('Chưa có topping.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              for (final t in _line.toppings)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                            IconButton(
                              tooltip: 'Bỏ topping',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() => _line.toppings.remove(t)),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('+ ${formatVnd(t.unitPrice)} / phần'),
                            if (!t.active) const WarningChip('Đã ngừng dùng'),
                          ],
                        ),
                        const SizedBox(height: 8),
                        IntStepper(
                          value: t.portions,
                          max: 99,
                          suffix: 'phần',
                          onChanged: (v) => setState(() => t.portions = v),
                        ),
                      ],
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _addTopping,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Thêm topping'),
                ),
              ),
              const SizedBox(height: 24),
              Card(
                margin: EdgeInsets.zero,
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${_line.quantity} × ${formatVnd(itemPriceWithToppings(charge))}'
                        '${charge.toppings.isEmpty ? '' : ' (gồm topping ${formatVnd(toppingAmountPerItem(charge))})'}',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tiền dòng: ${formatVnd(lineTotal(charge))}',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              if (widget.canDelete) ...[
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                  onPressed: () => Navigator.of(context).pop(const LineEditResult.delete()),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa dòng'),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: _done,
                  icon: const Icon(Icons.check),
                  label: const Text('Xong'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
