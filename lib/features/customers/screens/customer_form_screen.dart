import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/phone.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../stores/data/store_session.dart';
import '../data/customer_repository.dart';
import '../models/customer.dart';

/// Thêm khách mới ([customerId] = null) hoặc sửa khách có sẵn.
class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, required this.session, this.customerId});

  final StoreSession session;
  final String? customerId;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  static const _repo = CustomerRepository();

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _storeId;
  List<Customer> _samePhone = const [];
  Timer? _phoneDebounce;

  /// Khách khác trùng tên → CHẶN lưu (khác với trùng SĐT chỉ cảnh báo).
  DuplicateName? _sameName;

  bool get _isEdit => widget.customerId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isEdit) {
      final row = await appDb.getOptional('SELECT * FROM customers WHERE id = ?', [widget.customerId]);
      if (row != null) {
        final c = Customer.fromRow(row);
        _storeId = row['store_id'] as String?;
        _name.text = c.name;
        _phone.text = c.phone ?? '';
        _address.text = c.address ?? '';
        _note.text = c.note ?? '';
      }
    } else {
      _storeId = widget.session.current?.storeId;
    }
    if (mounted) setState(() => _loading = false);
    _checkSamePhone();
  }

  @override
  void dispose() {
    _phoneDebounce?.cancel();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  void _onPhoneChanged(String _) {
    _phoneDebounce?.cancel();
    _phoneDebounce = Timer(const Duration(milliseconds: 300), _checkSamePhone);
  }

  /// Trùng SĐT với khách khác trong cửa hàng: chỉ cảnh báo, vẫn cho lưu.
  Future<void> _checkSamePhone() async {
    final storeId = _storeId;
    final phone = normalizeVnPhone(_phone.text);
    if (storeId == null || validateVnPhone(phone) != null) {
      if (mounted && _samePhone.isNotEmpty) setState(() => _samePhone = const []);
      return;
    }
    final same = await _repo.findSamePhone(storeId, phone, excludeId: widget.customerId);
    if (mounted) setState(() => _samePhone = same);
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = cleanName(_name.text);
    final phone = normalizeVnPhone(_phone.text);
    try {
      final same = await _repo.findSameName(storeId, name, excludeId: widget.customerId);
      if (same != null) {
        if (mounted) setState(() => _sameName = same);
        return;
      }
      if (_isEdit) {
        await _repo.update(
          widget.customerId!,
          name: name,
          phone: phone,
          address: _address.text,
          note: _note.text,
        );
      } else {
        await _repo.insert(
          storeId: storeId,
          name: name,
          phone: phone,
          address: _address.text,
          note: _note.text,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Đã lưu "$name"' : 'Đã thêm khách "$name"')),
      );
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return FormPage(
      title: _isEdit ? 'Sửa khách hàng' : 'Thêm khách hàng',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: !_isEdit,
          decoration: const InputDecoration(labelText: 'Tên khách *'),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_sameName != null) setState(() => _sameName = null);
          },
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên khách' : null,
        ),
        if (_sameName case final same?)
          DuplicateNameBox(
            entityLabel: 'khách',
            name: same.name,
            isActive: same.isActive,
            example: 'Chị Lan – Q7',
            onOpen: () => context.push('/customers/${same.id}'),
          ),
        formGap,
        TextFormField(
          controller: _phone,
          decoration: const InputDecoration(
            labelText: 'Số điện thoại',
            hintText: 'Ví dụ: 0912345678',
          ),
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(12),
          ],
          textInputAction: TextInputAction.next,
          onChanged: _onPhoneChanged,
          validator: validateVnPhone,
        ),
        if (_samePhone.isNotEmpty) _SamePhoneWarning(customers: _samePhone),
        formGap,
        TextFormField(
          controller: _address,
          decoration: const InputDecoration(labelText: 'Địa chỉ'),
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 3,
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

class _SamePhoneWarning extends StatelessWidget {
  const _SamePhoneWarning({required this.customers});

  final List<Customer> customers;

  @override
  Widget build(BuildContext context) {
    final names = customers.map((c) => '"${c.name}"').join(', ');
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade300),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.orange.shade900),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Số điện thoại này trùng với khách $names. Bạn vẫn có thể lưu.',
              style: TextStyle(color: Colors.orange.shade900),
            ),
          ),
        ],
      ),
    );
  }
}
