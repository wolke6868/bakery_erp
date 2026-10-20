import 'package:flutter/material.dart';

import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/form_page.dart';

/// Kết quả hộp nhập số lượng: lưu số lượng mới, hoặc xóa dòng.
class QuantityResult {
  const QuantityResult.save(double this.quantity) : delete = false;
  const QuantityResult.delete()
      : quantity = null,
        delete = true;

  final double? quantity;
  final bool delete;
}

/// Hộp nhập định lượng cho 1 cái bánh (hoặc 1 phần topping), đơn vị gốc hiện
/// ngay cạnh ô. [initial] khác null = đang sửa → có thêm nút "Xóa dòng".
Future<QuantityResult?> showRecipeQuantityDialog(
  BuildContext context, {
  required String ingredientName,
  required String baseUnit,
  double? initial,
  String perLabel = 'cho 1 cái bánh',
}) {
  return showDialog<QuantityResult>(
    context: context,
    builder: (context) => _QuantityDialog(
      ingredientName: ingredientName,
      baseUnit: baseUnit,
      initial: initial,
      perLabel: perLabel,
    ),
  );
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.ingredientName,
    required this.baseUnit,
    required this.initial,
    required this.perLabel,
  });

  final String ingredientName;
  final String baseUnit;
  final double? initial;
  final String perLabel;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _quantity = TextEditingController(
    text: widget.initial == null ? '' : formatVnNumber(widget.initial!),
  );

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await commitTyping();
    if (!mounted || !_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(QuantityResult.save(parseVnNumber(_quantity.text)!));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final editing = widget.initial != null;
    return AlertDialog(
      title: Text(widget.ingredientName),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _quantity,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Số lượng ${widget.perLabel}',
            suffixText: widget.baseUnit,
            helperText: 'Theo đơn vị gốc (${widget.baseUnit}), tối đa 3 số lẻ',
          ),
          keyboardType: vnNumberKeyboard,
          inputFormatters: vnNumberInputFormatters,
          validator: validatePositiveNumber,
          onFieldSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => Navigator.of(context).pop(const QuantityResult.delete()),
            child: const Text('Xóa dòng'),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Hủy')),
        FilledButton(onPressed: _save, child: const Text('Lưu')),
      ],
    );
  }
}
