import 'package:flutter/material.dart';

import '../../../core/calc/recipe_calc.dart';
import '../../../core/data/app_database.dart';
import '../../../core/l10n/vi_picker_localizations.dart';
import '../../../core/utils/vn_date.dart';
import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/picker_sheet.dart';
import '../data/purchase_repository.dart';
import '../models/purchase.dart';
import '../models/shopping.dart';
import '../widgets/batch_pick_sheet.dart';
import '../widgets/purchase_item_sheet.dart';

/// MÀN ĐI CHỢ của 1 phiếu (bước 5.1) – dùng 1 tay ngoài chợ, chạy offline:
/// chip các đợt · "Đã mua X/Y món · Z đ" · danh sách Cần mua (Nguyên liệu – ghim đứng đầu, in đậm –
/// rồi Vật tư; không có bán thành phẩm) · bấm dòng để nhập / sửa · "+ Thêm món ngoài danh sách" ·
/// đổi ngày / ghi chú phiếu.
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key, required this.purchaseId});

  final String purchaseId;

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  static const _repo = PurchaseRepository();

  // StreamBuilder ở GỐC màn (quy tắc luồng dữ liệu – không đặt giữa danh sách).
  late final Stream<ShoppingData?> _stream = _repo.watchShopping(widget.purchaseId);

  Future<void> _openRow(ShoppingRow row) => showPurchaseItemSheet(
    context,
    purchaseId: widget.purchaseId,
    ingredient: row.ingredient,
    existing: row.item,
    suggested: row.suggested,
  );

  /// "+ Thêm món ngoài danh sách": mọi Nguyên liệu / Vật tư đang dùng (không có bán thành phẩm).
  Future<void> _addOther(Purchase purchase) async {
    final rows = await appDb.getAll(
      "SELECT * FROM ingredients WHERE store_id = ? AND is_active = 1 AND kind <> 'semi'",
      [purchase.storeId],
    );
    final items = [
      for (final r in rows)
        CalcIngredient(
          id: r['id'] as String,
          name: r['name'] as String? ?? '',
          kind: IngredientKind.fromCode(r['kind'] as String?),
          baseUnit: r['base_unit'] as String? ?? '',
          purchaseUnit: r['purchase_unit'] as String?,
          purchaseFactor: (r['purchase_factor'] as num?)?.toDouble(),
          isPinned: (r['is_pinned'] as int? ?? 0) != 0,
        ),
    ];
    if (!mounted) return;
    final picked = await showPickerSheet<CalcIngredient>(
      context,
      title: 'Thêm món ngoài danh sách',
      items: items,
      nameOf: (i) => i.name,
      subtitleOf: (i) => 'mua theo ${i.purchaseUnit ?? i.baseUnit}',
      groupOf: (i) => i.kind.label,
      groupOrder: [IngredientKind.raw.label, IngredientKind.packaging.label],
      searchHint: 'Tìm nguyên liệu / vật tư (không cần dấu)',
      emptyText: 'Chưa có nguyên liệu / vật tư đang dùng.',
    );
    final ingredient = picked?.item;
    if (ingredient == null || !mounted) return;
    final existing = purchase.itemOf(ingredient.id);
    await showPurchaseItemSheet(
      context,
      purchaseId: widget.purchaseId,
      ingredient: ingredient,
      existing: existing,
      askMerge: existing != null,
    );
  }

  Future<void> _editInfo(Purchase purchase) async {
    final vn = vnNow(purchase.purchasedAt);
    var date = DateTime(vn.year, vn.month, vn.day);
    var time = TimeOfDay(hour: vn.hour, minute: vn.minute);
    final note = TextEditingController(text: purchase.note ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Thông tin phiếu'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatDueDate(date, hhmm(time.hour, time.minute)) ?? '',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () async {
                      final today = vnToday();
                      final picked = await showVnDatePicker(
                        context,
                        initialDate: date,
                        firstDate: DateTime(today.year - 1),
                        lastDate: DateTime(today.year + 1),
                        helpText: 'Ngày đi chợ',
                      );
                      if (picked != null) setState(() => date = picked);
                    },
                    child: const Text('Đổi ngày'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final picked = await showVnTimePicker(context, initialTime: time, helpText: 'Giờ đi chợ');
                      if (picked != null) setState(() => time = picked);
                    },
                    child: const Text('Đổi giờ'),
                  ),
                ],
              ),
              TextField(
                controller: note,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Ghi chú phiếu (ví dụ: chợ Bến Thành)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Hủy')),
            FilledButton(
              onPressed: () async {
                FocusManager.instance.primaryFocus?.unfocus();
                await WidgetsBinding.instance.endOfFrame;
                if (context.mounted) Navigator.of(context).pop(true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _repo.updateInfo(purchase.id, purchasedAtUtc: vnToUtc(date, time.hour, time.minute), note: note.text);
    }
    note.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final data = snapshot.data;
        if (data == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(icon: Icons.shopping_cart_outlined, message: 'Phiếu đi chợ này không còn.'),
          );
        }
        final theme = Theme.of(context);
        final p = data.purchase;
        final list = data.list;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Đi chợ'),
            actions: [
              IconButton(
                tooltip: 'Đổi ngày / ghi chú phiếu',
                icon: const Icon(Icons.edit_calendar_outlined),
                onPressed: () => _editInfo(p),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(spacing: 6, runSpacing: 6, children: [for (final b in data.batches) BatchColorChip(b)]),
                        const SizedBox(height: 8),
                        Text(
                          'Đã mua ${list.boughtCount}/${list.rowCount} món · ${formatVnd(p.total)}',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(p.purchasedAtText, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                        if (p.note?.isNotEmpty ?? false)
                          Text(p.note!, style: const TextStyle(fontStyle: FontStyle.italic)),
                      ],
                    ),
                  ),
                ),
                if (list.rowCount == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Chưa có gì cần mua – các đợt chưa có đơn hợp lệ, hoặc bánh chưa có công thức.',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                if (list.raw.isNotEmpty) ...[
                  SectionTitle('${IngredientKind.raw.label} (${list.raw.length})'),
                  for (final r in list.raw) _ShoppingRowTile(row: r, onTap: () => _openRow(r)),
                ],
                if (list.packaging.isNotEmpty) ...[
                  SectionTitle('${IngredientKind.packaging.label} (${list.packaging.length})'),
                  for (final r in list.packaging) _ShoppingRowTile(row: r, onTap: () => _openRow(r)),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _addOther(p),
                    icon: const Icon(Icons.add),
                    label: const Text('Thêm món ngoài danh sách'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 1 dòng Cần mua: tên (ghim → in đậm) + "còn cần N kg" / "Đủ" / "✓ Đã mua …". Cả dòng bấm được.
class _ShoppingRowTile extends StatelessWidget {
  const _ShoppingRowTile({required this.row, required this.onTap});

  final ShoppingRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final i = row.ingredient;
    final unit = i.purchaseUnit ?? i.baseUnit;
    final item = row.item;
    final bought = Colors.green.shade900;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: item != null ? Colors.green.shade50 : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (i.isPinned)
                            const Padding(
                              padding: EdgeInsets.only(top: 3, right: 4),
                              child: Icon(Icons.push_pin, size: 18),
                            ),
                          Expanded(
                            child: Text(
                              i.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: i.isPinned ? FontWeight.w900 : FontWeight.w600,
                                fontSize: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (item != null)
                        Text(
                          '✓ Đã mua ${formatVnNumber(item.quantity)} ${item.purchaseUnit.isEmpty ? unit : item.purchaseUnit}'
                          ' · ${formatVnd(item.totalPrice)}'
                          '${item.unitPriceValue == null ? '' : ' (≈ ${formatVnd(item.unitPriceValue!.round())}/${item.purchaseUnit.isEmpty ? unit : item.purchaseUnit})'}',
                          style: TextStyle(color: bought, fontWeight: FontWeight.w700),
                        ),
                      if (row.isEnough)
                        Text(
                          item == null ? 'Đủ' : 'Đủ cho các đợt',
                          style: TextStyle(color: bought, fontWeight: FontWeight.w600),
                        )
                      else
                        Text(
                          'còn cần ${formatVnNumber(row.suggested)} $unit',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  item != null ? Icons.check_circle : Icons.add_shopping_cart,
                  color: item != null ? bought : theme.colorScheme.primary,
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
