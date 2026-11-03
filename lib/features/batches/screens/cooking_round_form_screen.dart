import 'package:flutter/material.dart';

import '../../../core/calc/cooking_calc.dart';
import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../../orders/screens/order_form_screen.dart' show ErrorText;
import '../data/cooking_repository.dart';
import '../models/cooking_round.dart';

/// 1 loại bánh trong form ghi số đã nấu.
class CookingFormLine {
  const CookingFormLine({required this.productId, required this.name, required this.missing});

  final String productId;
  final String name;

  /// Còn thiếu (gợi ý mờ trong ô).
  final int missing;
}

/// Mở form "Ghi số đã nấu" (thêm lượt khi [round] = null, hoặc sửa / xóa 1 lượt).
/// Trả về true nếu đã lưu / xóa.
Future<bool?> showCookingRoundForm(
  BuildContext context, {
  required String batchId,
  required String storeId,
  required List<CookingFormLine> lines,
  CookingRound? round,
}) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => CookingRoundFormScreen(batchId: batchId, storeId: storeId, lines: lines, round: round),
  ),
);

/// Form ghi số đã nấu (bước 4.1, TÙY CHỌN – chỉ để ước chừng tiến độ): 1 ô số nguyên cho MỖI loại
/// bánh đang có trong đợt (ô trống = 0, gợi ý mờ là số còn thiếu), ngày giờ (mặc định bây giờ),
/// ghi chú. Phải có ít nhất 1 ô > 0. Không đếm theo topping, không ghi bánh hỏng.
class CookingRoundFormScreen extends StatefulWidget {
  const CookingRoundFormScreen({
    super.key,
    required this.batchId,
    required this.storeId,
    required this.lines,
    this.round,
  });

  final String batchId;
  final String storeId;
  final List<CookingFormLine> lines;
  final CookingRound? round;

  @override
  State<CookingRoundFormScreen> createState() => _CookingRoundFormScreenState();
}

class _CookingRoundFormScreenState extends State<CookingRoundFormScreen> {
  static const _repo = CookingRepository();

  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _qty;
  final _note = TextEditingController();
  late DateTime _date; // ngày theo giờ Việt Nam
  late TimeOfDay _time;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.round != null;

  @override
  void initState() {
    super.initState();
    final r = widget.round;
    final old = {for (final i in r?.items ?? const <CookingRoundItem>[]) i.productId: i.quantity};
    _qty = {
      for (final l in widget.lines)
        l.productId: TextEditingController(text: old[l.productId] == null ? '' : '${old[l.productId]}'),
    };
    _note.text = r?.note ?? '';
    final vn = vnNow(r?.cookedAt);
    _date = DateTime(vn.year, vn.month, vn.day);
    _time = TimeOfDay(hour: vn.hour, minute: vn.minute);
  }

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  /// Ô trống = 0; số nguyên ≥ 0.
  static int _parse(String text) => text.trim().isEmpty ? 0 : (parseVnNumber(text)?.round() ?? -1);

  static String? _validate(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final n = parseVnNumber(v);
    if (n == null || n < 0 || n != n.roundToDouble()) return 'Nhập số nguyên ≥ 0 (để trống = 0)';
    return null;
  }

  Future<void> _pickDate() async {
    final today = vnToday();
    final picked = await showVnDatePicker(
      context,
      initialDate: _date,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 1),
      helpText: 'Ngày nấu',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showVnTimePicker(context, initialTime: _time, helpText: 'Giờ nấu');
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final quantities = {for (final e in _qty.entries) e.key: _parse(e.value.text)};
    final error = validateCookedQuantities(quantities);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.save(
        roundId: widget.round?.id,
        batchId: widget.batchId,
        storeId: widget.storeId,
        cookedAtUtc: vnToUtc(_date, _time.hour, _time.minute),
        note: _note.text,
        quantities: quantities,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final r = widget.round!;
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa lượt ${r.roundNo}?',
      message: 'Xóa hẳn lượt nấu này. Không hoàn tác được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    await _repo.delete(r.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormPage(
      title: _isEdit ? 'Sửa lượt ${widget.round!.roundNo}' : 'Ghi số đã nấu',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        Text(
          'Không bắt buộc – chỉ để ước chừng tiến độ. Ô trống = 0.',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        formGap,
        for (final l in widget.lines) ...[
          VnNumberField(
            controller: _qty[l.productId]!,
            kind: VnNumberKind.decimal,
            maxDecimals: 0,
            labelText: l.name,
            hintText: l.missing > 0 ? 'còn thiếu ${formatVnNumber(l.missing)}' : '0',
            unitLabel: 'cái',
            validator: _validate,
          ),
          const SizedBox(height: 12),
        ],
        Text('Ngày giờ nấu', style: theme.textTheme.labelLarge),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.event, color: theme.colorScheme.primary),
            Text(
              formatDueDate(_date, hhmm(_time.hour, _time.minute)) ?? '',
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            TextButton(onPressed: _pickDate, child: const Text('Đổi ngày')),
            TextButton(onPressed: _pickTime, child: const Text('Đổi giờ')),
          ],
        ),
        formGap,
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú (ví dụ: nồi 1)'),
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 3,
        ),
        if (_error != null) ...[formGap, ErrorText(_error!)],
        if (_isEdit) ...[
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa lượt này'),
            ),
          ),
        ],
      ],
    );
  }
}
