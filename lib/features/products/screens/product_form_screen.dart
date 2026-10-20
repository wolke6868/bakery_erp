import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../stores/data/store_session.dart';
import '../data/product_repository.dart';
import '../models/product.dart';

/// Thêm bánh mới ([productId] = null) hoặc sửa bánh có sẵn.
/// Thêm xong → mở luôn chi tiết bánh để nhập công thức.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, required this.session, this.productId});

  final StoreSession session;
  final String? productId;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const _repo = ProductRepository();

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _description = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _storeId;
  DuplicateName? _sameName;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isEdit) {
      final row = await appDb.getOptional('SELECT * FROM products WHERE id = ?', [widget.productId]);
      if (row != null) {
        final p = Product.fromRow(row);
        _storeId = row['store_id'] as String?;
        _name.text = p.name;
        _price.text = formatVnNumber(p.price, maxDecimals: 0);
        _description.text = p.description ?? '';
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
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = cleanName(_name.text);
    final price = parseVnd(_price.text)!;
    try {
      final same = await _repo.findSameName(storeId, name, excludeId: widget.productId);
      if (same != null) {
        if (mounted) setState(() => _sameName = same);
        return;
      }
      if (_isEdit) {
        await _repo.update(widget.productId!, name: name, price: price, description: _description.text);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã lưu "$name"')));
        context.pop();
      } else {
        final id = await _repo.insert(
          storeId: storeId,
          name: name,
          price: price,
          description: _description.text,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã thêm bánh "$name". Hãy nhập công thức.')),
        );
        context.pushReplacement('/settings/products/$id');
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
      title: _isEdit ? 'Sửa bánh' : 'Thêm bánh',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: !_isEdit,
          decoration: const InputDecoration(labelText: 'Tên bánh *', hintText: 'Ví dụ: Bông lan trứng muối'),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_sameName != null) setState(() => _sameName = null);
          },
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên bánh' : null,
        ),
        if (_sameName case final same?)
          DuplicateNameBox(
            entityLabel: 'bánh',
            name: same.name,
            isActive: same.isActive,
            example: 'Bông lan trứng muối size lớn',
            onOpen: () => context.push('/settings/products/${same.id}'),
          ),
        formGap,
        TextFormField(
          controller: _price,
          decoration: InputDecoration(
            labelText: 'Giá bán *',
            hintText: 'Ví dụ: 150.000',
            suffixText: 'đ',
            helperText: _isEdit ? 'Đổi giá không ảnh hưởng các đơn đã tạo' : null,
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [VndInputFormatter()],
          textInputAction: TextInputAction.next,
          validator: (v) => validateVnd(v),
        ),
        formGap,
        TextFormField(
          controller: _description,
          decoration: const InputDecoration(labelText: 'Mô tả'),
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 5,
        ),
      ],
    );
  }
}
