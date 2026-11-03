import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../stores/data/store_session.dart';
import '../data/batch_repository.dart';
import '../models/batch.dart';

/// Tạo đợt mới ([batchId] = null) hoặc sửa đợt: tên, ngày giao dự kiến, ghi chú.
/// Trùng tên với đợt khác chỉ CẢNH BÁO, vẫn cho lưu.
class BatchFormScreen extends StatefulWidget {
  const BatchFormScreen({super.key, required this.session, this.batchId});

  final StoreSession session;
  final String? batchId;

  @override
  State<BatchFormScreen> createState() => _BatchFormScreenState();
}

class _BatchFormScreenState extends State<BatchFormScreen> {
  static const _repo = BatchRepository();

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date;
  String? _storeId;
  bool _loading = true;
  bool _saving = false;
  Batch? _sameName;

  bool get _isEdit => widget.batchId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _storeId = widget.session.current?.storeId;
    if (_isEdit) {
      final b = await _repo.loadBatch(widget.batchId!);
      if (b != null) {
        _storeId = b.storeId;
        _name.text = b.name;
        _note.text = b.note ?? '';
        _date = b.expectedDate;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _checkName() async {
    final storeId = _storeId;
    final name = _name.text;
    if (storeId == null || name.trim().isEmpty) {
      if (_sameName != null) setState(() => _sameName = null);
      return;
    }
    final same = await _repo.findSameName(storeId, name, excludeId: widget.batchId);
    if (mounted && _name.text == name) setState(() => _sameName = same);
  }

  Future<void> _pickDate() async {
    final today = vnToday();
    final picked = await showVnDatePicker(
      context,
      initialDate: _date ?? today,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 2),
      helpText: 'Ngày giao dự kiến',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _repo.update(widget.batchId!, name: _name.text, expectedDate: _date, note: _note.text);
        if (mounted) context.pop();
      } else {
        // Màu đợt tự chọn ngẫu nhiên trong repository (người dùng không chọn màu).
        final id = await _repo.insert(storeId: storeId, name: _name.text, expectedDate: _date, note: _note.text);
        if (mounted) context.pushReplacement('/batches/$id');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final theme = Theme.of(context);
    final same = _sameName;
    return FormPage(
      title: _isEdit ? 'Sửa đợt' : 'Tạo đợt bánh',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Tên đợt *', hintText: 'Ví dụ: Tết 2027 – đợt 1'),
          textCapitalization: TextCapitalization.sentences,
          autofocus: !_isEdit,
          onChanged: (_) => _checkName(),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Nhập tên đợt' : null,
        ),
        if (same != null)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'Đã có đợt tên "${same.name}" (${same.status.label}). Vẫn lưu được, '
              'nhưng nên đặt tên dễ phân biệt.',
              style: TextStyle(color: Colors.orange.shade900),
            ),
          ),
        formGap,
        Text('Ngày giao dự kiến (không bắt buộc)', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.event, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                formatDueDate(_date, null) ?? 'Chưa chọn',
                style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (_date != null)
              IconButton(
                tooltip: 'Bỏ ngày',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _date = null),
              ),
            TextButton(onPressed: _pickDate, child: Text(_date == null ? 'Chọn ngày' : 'Đổi')),
          ],
        ),
        formGap,
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 5,
        ),
      ],
    );
  }
}
