import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/calc/batch_calc.dart';
import '../../batches/data/batch_repository.dart';
import '../../batches/models/batch.dart';
import '../data/purchase_repository.dart';

/// Chip màu đợt (tên đợt trên nền màu đợt).
class BatchColorChip extends StatelessWidget {
  const BatchColorChip(this.batch, {super.key});

  final Batch batch;

  @override
  Widget build(BuildContext context) {
    final c = batch.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.header, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bakery_dining, size: 16, color: c.ink),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              batch.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bảng chọn các đợt gắn với phiếu đi chợ: chip màu đợt, chọn nhiều; chỉ đợt CHƯA Hoàn thành
/// (đợt đã gắn sẵn mà đã Hoàn thành vẫn hiện, đã chọn, không bỏ chọn lại được sau khi bỏ).
/// Trả về danh sách id đã chọn (≥ 1) hoặc null nếu đóng.
Future<List<String>?> pickPurchaseBatches(
  BuildContext context, {
  required String storeId,
  required List<String> initial,
  required String title,
  required String confirmLabel,
}) async {
  final open = await const BatchRepository().loadOpen(storeId);
  final extra = <Batch>[];
  for (final id in initial) {
    if (!open.any((b) => b.id == id)) {
      final b = await const BatchRepository().loadBatch(id);
      if (b != null) extra.add(b);
    }
  }
  if (!context.mounted) return null;
  final all = [...open, ...extra];
  final selected = {...initial};
  return showModalBottomSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Tiền mỗi món sẽ chia cho các đợt theo lượng nguyên liệu mỗi đợt cần.'),
            const SizedBox(height: 12),
            if (all.isEmpty) const Text('Không có đợt nào chưa Hoàn thành.'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in all)
                  FilterChip(
                    avatar: Icon(Icons.bakery_dining, size: 18, color: b.color.ink),
                    label: Text(
                      b.name,
                      style: TextStyle(color: b.color.ink, fontWeight: FontWeight.w700),
                    ),
                    backgroundColor: b.color.row,
                    selectedColor: b.color.header,
                    checkmarkColor: b.color.ink,
                    selected: selected.contains(b.id),
                    // Đợt Hoàn thành không gắn mới được.
                    onSelected: b.status == BatchStatus.completed && !selected.contains(b.id)
                        ? null
                        : (v) => setState(() => v ? selected.add(b.id) : selected.remove(b.id)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: selected.isEmpty ? null : () => Navigator.of(context).pop(selected.toList()),
                icon: const Icon(Icons.shopping_cart_outlined),
                label: Text(selected.isEmpty ? 'Chọn ít nhất 1 đợt' : confirmLabel),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// "🛒 Đi chợ" từ chi tiết đợt: chọn đợt (mặc định đợt đang mở) → tạo phiếu (ngày = bây giờ) → mở
/// màn đi chợ. [onlyThisBatch] = "Đi chợ bổ sung": tạo ngay phiếu chỉ gắn đợt này.
Future<void> startShopping(BuildContext context, Batch batch, {bool onlyThisBatch = false}) async {
  final ids = onlyThisBatch
      ? [batch.id]
      : await pickPurchaseBatches(
          context,
          storeId: batch.storeId,
          initial: [batch.id],
          title: 'Đi chợ cho đợt nào?',
          confirmLabel: 'Bắt đầu đi chợ',
        );
  if (ids == null || !context.mounted) return;
  try {
    final id = await const PurchaseRepository().create(storeId: batch.storeId, batchIds: ids);
    if (context.mounted) context.push('/purchases/$id');
  } on StateError catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  }
}
