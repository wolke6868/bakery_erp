import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../../core/widgets/vn_number_field.dart';
import '../../stores/data/store_session.dart';
import '../data/topping_repository.dart';
import '../models/topping.dart';

/// Thêm topping mới ([toppingId] = null) hoặc sửa topping có sẵn.
/// Thêm xong → mở luôn chi tiết topping (để nhập công thức nếu cần).
class ToppingFormScreen extends StatefulWidget {
  const ToppingFormScreen({super.key, required this.session, this.toppingId});

  final StoreSession session;
  final String? toppingId;

  @override
  State<ToppingFormScreen> createState() => _ToppingFormScreenState();
}

class _ToppingFormScreenState extends State<ToppingFormScreen> {
  static const _repo = ToppingRepository();

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _storeId;
  DuplicateName? _sameName;

  bool get _isEdit => widget.toppingId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isEdit) {
      final row = await appDb.getOptional('SELECT * FROM toppings WHERE id = ?', [widget.toppingId]);
      if (row != null) {
        final t = Topping.fromRow(row);
        _storeId = t.storeId;
        _name.text = t.name;
        _price.text = formatVnNumber(t.price, maxDecimals: 0);
      }
    } else {
      _storeId = widget.session.current?.storeId;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = cleanName(_name.text);
    final price = parseVnd(_price.text)!;
    try {
      final same = await _repo.findSameName(storeId, name, excludeId: widget.toppingId);
      if (same != null) {
        if (mounted) setState(() => _sameName = same);
        return;
      }
      if (_isEdit) {
        await _repo.update(widget.toppingId!, name: name, price: price);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã lưu "$name"')));
        context.pop();
      } else {
        final id = await _repo.insert(storeId: storeId, name: name, price: price);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã thêm topping "$name"')),
        );
        context.pushReplacement('/settings/toppings/$id');
      }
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
      title: _isEdit ? 'Sửa topping' : 'Thêm topping',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: !_isEdit,
          decoration: const InputDecoration(labelText: 'Tên topping *', hintText: 'Ví dụ: Thêm trứng muối'),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_sameName != null) setState(() => _sameName = null);
          },
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên topping' : null,
        ),
        if (_sameName case final same?)
          DuplicateNameBox(
            entityLabel: 'topping',
            name: same.name,
            isActive: same.isActive,
            example: 'Thêm trứng muối (2 quả)',
            onOpen: () => context.push('/settings/toppings/${same.id}'),
          ),
        formGap,
        VnNumberField(
          controller: _price,
          kind: VnNumberKind.money,
          labelText: 'Giá cộng thêm (cho 1 phần) *',
          hintText: 'Ví dụ: 10000',
          prefixText: '+ ',
          helperText: _isEdit
              ? 'Đổi giá không ảnh hưởng các đơn đã tạo'
              : 'Nhập 0 nếu topping không tính thêm tiền',
          textInputAction: TextInputAction.done,
          validator: (v) => validateVnd(v),
        ),
        formGap,
        Text(
          'Topping dùng được cho mọi loại bánh. Công thức (nếu tốn nguyên liệu) nhập ở màn '
          'chi tiết sau khi lưu.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
