import 'package:flutter/material.dart';

import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/phone.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/models/customer.dart';
import '../models/order_draft.dart';

/// Chọn khách cho đơn: bảng chọn tìm không dấu theo tên / SĐT (chỉ khách đang dùng)
/// + "Tạo nhanh khách" (tạo xong chọn sẵn). Trả về null nếu đóng mà không chọn.
Future<DraftCustomer?> pickCustomer(BuildContext context, String storeId) async {
  final rows = await appDb.getAll(
    'SELECT * FROM customers WHERE store_id = ? AND is_active = 1',
    [storeId],
  );
  final customers = rows.map(Customer.fromRow).toList();
  if (!context.mounted) return null;

  final picked = await showPickerSheet<Customer>(
    context,
    title: 'Chọn khách',
    items: customers,
    nameOf: (c) => c.name,
    phoneOf: (c) => c.phone,
    subtitleOf: (c) => [
      if (c.hasPhone) formatVnPhone(c.phone),
      if (c.address != null && c.address!.isNotEmpty) c.address!,
    ].join(' · '),
    searchHint: 'Tìm theo tên hoặc số điện thoại',
    emptyText: 'Không tìm thấy khách. Bấm "Tạo nhanh khách" ở trên.',
    createLabel: 'Tạo nhanh khách',
  );
  if (picked == null || !context.mounted) return null;
  if (picked.item case final c?) {
    return DraftCustomer(id: c.id, name: c.name, phone: c.phone, address: c.address);
  }
  return showQuickCustomerDialog(context, storeId: storeId, initial: picked.createName ?? '');
}

/// Hộp "Tạo nhanh khách": tên + SĐT, đúng quy tắc không trùng tên. Trả về khách vừa tạo.
Future<DraftCustomer?> showQuickCustomerDialog(
  BuildContext context, {
  required String storeId,
  String initial = '',
}) {
  // Chữ đang tìm toàn là số → điền vào ô SĐT, còn lại điền vào ô tên.
  final isPhone = RegExp(r'^[\d\s.+]+$').hasMatch(initial) && initial.trim().isNotEmpty;
  return showDialog<DraftCustomer>(
    context: context,
    builder: (_) => _QuickCustomerDialog(
      storeId: storeId,
      initialName: isPhone ? '' : initial,
      initialPhone: isPhone ? normalizeVnPhone(initial) : '',
    ),
  );
}

class _QuickCustomerDialog extends StatefulWidget {
  const _QuickCustomerDialog({required this.storeId, required this.initialName, required this.initialPhone});

  final String storeId;
  final String initialName;
  final String initialPhone;

  @override
  State<_QuickCustomerDialog> createState() => _QuickCustomerDialogState();
}

class _QuickCustomerDialogState extends State<_QuickCustomerDialog> {
  static const _repo = CustomerRepository();

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone);
  bool _saving = false;
  DuplicateName? _sameName;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await commitTyping();
    if (_saving || !mounted || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final name = cleanName(_name.text);
      final phone = normalizeVnPhone(_phone.text);
      final same = await _repo.findSameName(widget.storeId, name);
      if (same != null) {
        if (mounted) setState(() => _sameName = same);
        return;
      }
      final id = await _repo.insert(storeId: widget.storeId, name: name, phone: phone);
      if (mounted) {
        Navigator.of(context).pop(DraftCustomer(id: id, name: name, phone: phone.isEmpty ? null : phone));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Khách trùng tên: chọn luôn khách đó (nếu đang dùng) thay vì tạo mới.
  void _useExisting(DuplicateName same) async {
    final row = await appDb.getOptional('SELECT * FROM customers WHERE id = ?', [same.id]);
    if (row == null || !mounted) return;
    final c = Customer.fromRow(row);
    Navigator.of(context).pop(DraftCustomer(id: c.id, name: c.name, phone: c.phone, address: c.address));
  }

  @override
  Widget build(BuildContext context) {
    final same = _sameName;
    return AlertDialog(
      title: const Text('Tạo nhanh khách'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                autofocus: widget.initialName.isEmpty,
                decoration: const InputDecoration(labelText: 'Tên khách *'),
                textCapitalization: TextCapitalization.words,
                onChanged: (_) {
                  if (_sameName != null) setState(() => _sameName = null);
                },
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên khách' : null,
              ),
              if (same != null) ...[
                DuplicateNameBox(
                  entityLabel: 'khách',
                  name: same.name,
                  isActive: same.isActive,
                  example: 'Chị Lan – Q7',
                  onOpen: () => _useExisting(same),
                ),
              ],
              formGap,
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
                keyboardType: TextInputType.phone,
                validator: validateVnPhone,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Hủy')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Tạo và chọn')),
      ],
    );
  }
}
