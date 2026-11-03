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
import '../data/ingredient_repository.dart';
import '../models/ingredient.dart';
import '../widgets/kind_selector.dart';
import '../widgets/unit_field.dart';

/// Thêm nguyên liệu mới ([ingredientId] = null) hoặc sửa nguyên liệu có sẵn.
/// 3 loại: Nguyên liệu / Vật tư (có đơn vị mua + hệ số) và Bán thành phẩm
/// (không mua ngoài chợ, có "1 mẻ ra bao nhiêu").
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
  final _batchYield = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _storeId;
  IngredientKind _kind = IngredientKind.raw;

  /// Nguyên liệu chính (ghim) – chỉ cho Nguyên liệu / Vật tư.
  bool _pinned = false;

  /// Đang được dùng ở đâu (khóa đơn vị gốc / khóa đổi Loại).
  IngredientUsage? _usage;

  /// Nút chọn nhanh: đơn vị mặc định + đơn vị cửa hàng đã dùng.
  List<String> _baseQuick = quickBaseUnits;
  List<String> _purchaseQuick = quickPurchaseUnits;

  /// Hệ số đang là số tự điền (đổi sang cặp đơn vị lạ thì xóa để người dùng nhập).
  bool _factorAutoFilled = false;

  DuplicateName? _sameName;

  bool get _isEdit => widget.ingredientId != null;
  bool get _isSemi => _kind == IngredientKind.semi;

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
        _kind = item.kind;
        _pinned = item.isPinned;
        _name.text = item.name;
        _baseUnit.text = item.baseUnit;
        _purchaseUnit.text = item.purchaseUnit;
        _factor.text = item.isSemi ? '' : formatVnNumber(item.purchaseFactor);
        _batchYield.text = item.batchYield == null ? '' : formatVnNumber(item.batchYield!);
        _usage = await _repo.getUsage(item.id);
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
    _batchYield.dispose();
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
    setState(() {}); // cập nhật hậu tố đơn vị của ô "1 mẻ ra"
  }

  Future<void> _save() async {
    final storeId = _storeId;
    if (_saving || storeId == null || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = cleanName(_name.text);
    final baseUnit = cleanName(_baseUnit.text);
    final purchaseUnit = _isSemi ? null : cleanName(_purchaseUnit.text);
    final factor = _isSemi ? null : parseVnNumber(_factor.text);
    final batchYield = _isSemi ? parseVnNumber(_batchYield.text) : null;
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
          kind: _kind,
          baseUnit: baseUnit,
          purchaseUnit: purchaseUnit,
          purchaseFactor: factor,
          batchYield: batchYield,
          isPinned: _pinned,
        );
      } else {
        id = await _repo.insert(
          storeId: storeId,
          name: name,
          kind: _kind,
          baseUnit: baseUnit,
          purchaseUnit: purchaseUnit,
          purchaseFactor: factor,
          batchYield: batchYield,
          isPinned: _pinned,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Đã lưu "$name"' : 'Đã thêm ${_kind.label.toLowerCase()} "$name"')),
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
    final usage = _usage;
    return FormPage(
      title: _isEdit ? 'Sửa nguyên liệu' : 'Thêm nguyên liệu',
      formKey: _formKey,
      saving: _saving,
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          autofocus: !_isEdit,
          decoration: const InputDecoration(labelText: 'Tên *', hintText: 'Ví dụ: Nếp, Lá chuối, Nếp xào'),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_sameName != null) setState(() => _sameName = null);
          },
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Hãy nhập tên' : null,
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
        KindSelector(
          value: _kind,
          onChanged: (kind) => setState(() => _kind = kind),
          lockedReason: (usage != null && usage.locksKind) ? usage.kindLockReason : null,
        ),
        if (!_isSemi)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _pinned,
            onChanged: (v) => setState(() => _pinned = v),
            secondary: const Icon(Icons.push_pin),
            title: const Text('Nguyên liệu chính – luôn hiện đầu bảng'),
            subtitle: const Text('Đứng đầu và in đậm trong bảng tổng nguyên liệu (Đợt bánh, Thử tính…)'),
          ),
        formGap,
        UnitField(
          controller: _baseUnit,
          label: 'Đơn vị gốc (dùng trong công thức) *',
          quickUnits: _baseQuick,
          onChanged: _onUnitsChanged,
          lockedReason: (usage != null && usage.allRecipes > 0)
              ? 'Đang dùng trong ${usage.allRecipes} công thức – đổi đơn vị gốc sẽ làm sai công thức.'
              : null,
        ),
        formGap,
        if (_isSemi) ..._semiFields() else ..._purchaseFields(),
      ],
    );
  }

  /// Bán thành phẩm: "1 mẻ ra [số] [đơn vị gốc]".
  List<Widget> _semiFields() {
    final unit = _baseUnit.text.trim();
    return [
      VnNumberField(
        controller: _batchYield,
        kind: VnNumberKind.decimal,
        labelText: '1 mẻ ra bao nhiêu *',
        prefixText: '1 mẻ ra  ',
        unitLabel: unit.isEmpty ? '(đơn vị gốc)' : unit,
        helperText: 'Theo đơn vị gốc. Ví dụ 1 mẻ nếp xào ra 5.000 g',
        validator: validatePositiveNumber,
      ),
      const SizedBox(height: 16),
      _ExplainBox(
        listenable: Listenable.merge([_baseUnit, _batchYield]),
        text: () => '${batchYieldSentence(parseVnNumber(_batchYield.text), _baseUnit.text)}. '
            'Bán thành phẩm không mua ngoài chợ – công thức 1 mẻ nhập ở màn chi tiết.',
      ),
    ];
  }

  /// Nguyên liệu / Vật tư: đơn vị mua + hệ số quy đổi.
  List<Widget> _purchaseFields() => [
        UnitField(
          controller: _purchaseUnit,
          label: 'Đơn vị mua (khi đi chợ) *',
          quickUnits: _purchaseQuick,
          onChanged: _onUnitsChanged,
        ),
        formGap,
        VnNumberField(
          controller: _factor,
          kind: VnNumberKind.decimal,
          labelText: 'Hệ số quy đổi *',
          unitLabel: _baseUnit.text.trim(),
          helperText: '1 đơn vị mua bằng bao nhiêu đơn vị gốc',
          onChanged: (_) => _factorAutoFilled = false,
          validator: validatePositiveNumber,
        ),
        const SizedBox(height: 16),
        _ExplainBox(
          listenable: Listenable.merge([_baseUnit, _purchaseUnit, _factor]),
          text: () => conversionSentence(_purchaseUnit.text, parseVnNumber(_factor.text), _baseUnit.text),
        ),
      ];
}

/// Câu giải thích luôn hiện dưới form, tự cập nhật khi gõ.
class _ExplainBox extends StatelessWidget {
  const _ExplainBox({required this.listenable, required this.text});

  final Listenable listenable;
  final String Function() text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: listenable,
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
            Expanded(child: Text(text(), style: theme.textTheme.titleMedium)),
          ],
        ),
      ),
    );
  }
}
