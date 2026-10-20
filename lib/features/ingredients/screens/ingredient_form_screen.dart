import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../../core/data/catalog_ops.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/form_page.dart';
import '../../stores/data/store_session.dart';
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';
import '../widgets/unit_field.dart';

/// Thêm nguyên liệu mới ([ingredientId] = null) hoặc sửa nguyên liệu có sẵn.
class IngredientFormScreen extends StatefulWidget {
  const IngredientFormScreen({super.key, required this.session, this.ingredientId, this.initialName});

  final StoreSession session;
  final String? ingredientId;

  /// Tên điền sẵn khi thêm mới (ví dụ chữ đang tìm trong bảng chọn nguyên liệu).
  final String? initialName;

  @override
  State<IngredientFormScreen> createState() => _IngredientFormScreenState();
}

class _IngredientFormScreenState extends State<IngredientFormScreen> {
  static const _repo = IngredientRepository();

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _baseUnit = TextEditingController();
  final _purchaseUnit = TextEditingController();
  final _factor = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _storeId;

  /// Số công thức đang dùng nguyên liệu này (> 0 thì khóa đơn vị gốc).
  int _recipeCount = 0;

  /// Nút chọn nhanh: đơn vị mặc định + đơn vị cửa hàng đã dùng.
  List<String> _baseQuick = quickBaseUnits;
  List<String> _purchaseQuick = quickPurchaseUnits;

  /// Hệ số đang là số tự điền (đổi sang cặp đơn vị lạ thì xóa để người dùng nhập).
  bool _factorAutoFilled = false;

  DuplicateName? _sameName;

  bool get _isEdit => widget.ingredientId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isEdit) {
      final row = await appDb.getOptional('SELECT * FROM ingredients WHERE id = ?', [widget.ingredientId]);
      if (row != null) {
        final item = Ingredient.fromRow(row);
        _storeId = row['store_id'] as String?;
        _name.text = item.name;
        _baseUnit.text = item.baseUnit;
        _purchaseUnit.text = item.purchaseUnit;
        _factor.text = formatVnNumber(item.purchaseFactor);
        _recipeCount = (await _repo.watchUsage(item.id).first).recipes;
      }
    } else {
      _storeId = widget.session.current?.storeId;
      _name.text = widget.initialName ?? '';
    }
    final storeId = _storeId;
    if (storeId != null) {
      final used = await _repo.usedUnits(storeId);
      _baseQuick = mergeUnits(quickBaseUnits, used.base);
      _purchaseQuick = mergeUnits(quickPurchaseUnits, used.purchase);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _baseUnit.dispose();
    _purchaseUnit.dispose();
    _factor.dispose();
    super.dispose();
  }

  /// Đổi đơn vị: kg→g, lít→ml = 1000, cùng đơn vị = 1 thì tự điền hệ số.
  void _onUnitsChanged() {
    final known = knownFactor(_purchaseUnit.text, _baseUnit.text);
    if (known != null) {
      _factor.text = formatVnNumber(known);
      _factorAutoFilled = true;
    } else if (_factorAutoFilled) {
      _factor.clear();
      _factorAutoFilled = false;
    }
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = cleanName(_name.text);
    final baseUnit = cleanName(_baseUnit.text);
    final purchaseUnit = cleanName(_purchaseUnit.text);
    final factor = parseVnNumber(_factor.text)!;
    try {
      final same = await _repo.findSameName(storeId, name, excludeId: widget.ingredientId);
      if (same != null) {
        if (mounted) setState(() => _sameName = same);
        return;
      }
      final String id;
      if (_isEdit) {
        id = widget.ingredientId!;
        await _repo.update(
          id,
          name: name,
          baseUnit: baseUnit,
          purchaseUnit: purchaseUnit,
          purchaseFactor: factor,
        );
      } else {
        id = await _repo.insert(
          storeId: storeId,
          name: name,
          baseUnit: baseUnit,
          purchaseUnit: purchaseUnit,
          purchaseFactor: factor,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Đã lưu "$name"' : 'Đã thêm nguyên liệu "$name"')),
      );
      // Trả về id để màn gọi (ví dụ công thức bánh) chọn sẵn nguyên liệu vừa tạo.
      context.pop(id);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final theme = Theme.of(context);
    return FormPage(
      title: _isEdit ? 'Sửa nguyên liệu' : 'Thêm nguyên liệu',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: !_isEdit,
          decoration: const InputDecoration(labelText: 'Tên nguyên liệu *', hintText: 'Ví dụ: Bột mì'),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_sameName != null) setState(() => _sameName = null);
          },
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên nguyên liệu' : null,
        ),
        if (_sameName case final same?)
          DuplicateNameBox(
            entityLabel: 'nguyên liệu',
            name: same.name,
            isActive: same.isActive,
            example: 'Bột mì số 13',
            onOpen: () => context.push('/settings/ingredients/${same.id}'),
          ),
        formGap,
        UnitField(
          controller: _baseUnit,
          label: 'Đơn vị gốc (dùng trong công thức) *',
          quickUnits: _baseQuick,
          onChanged: _onUnitsChanged,
          lockedReason: _recipeCount > 0
              ? 'Đang dùng trong $_recipeCount công thức – đổi đơn vị gốc sẽ làm sai công thức.'
              : null,
        ),
        formGap,
        UnitField(
          controller: _purchaseUnit,
          label: 'Đơn vị mua (khi đi chợ) *',
          quickUnits: _purchaseQuick,
          onChanged: _onUnitsChanged,
        ),
        formGap,
        TextFormField(
          controller: _factor,
          decoration: const InputDecoration(
            labelText: 'Hệ số quy đổi *',
            helperText: '1 đơn vị mua bằng bao nhiêu đơn vị gốc',
          ),
          keyboardType: vnNumberKeyboard,
          inputFormatters: vnNumberInputFormatters,
          onChanged: (_) => _factorAutoFilled = false,
          validator: validatePositiveNumber,
        ),
        const SizedBox(height: 16),
        // Câu giải thích luôn hiện, tự cập nhật khi gõ.
        ListenableBuilder(
          listenable: Listenable.merge([_baseUnit, _purchaseUnit, _factor]),
          builder: (context, _) => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    conversionSentence(
                      _purchaseUnit.text,
                      parseVnNumber(_factor.text),
                      _baseUnit.text,
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
