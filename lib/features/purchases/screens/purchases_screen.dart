import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/vn_number.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../batches/models/batch.dart';
import '../../stores/data/store_session.dart';
import '../data/purchase_repository.dart';
import '../models/purchase.dart';
import '../widgets/batch_pick_sheet.dart';

/// DANH SÁCH PHIẾU ĐI CHỢ (bước 5.1) – mới nhất trước: ngày, chip các đợt, số món, tổng tiền.
/// Bấm → màn đi chợ của phiếu. Menu: sửa các đợt gắn với phiếu, xóa phiếu.
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key, required this.session});

  final StoreSession session;

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  static const _repo = PurchaseRepository();

  String? _storeId;
  Stream<({List<Purchase> purchases, Map<String, Batch> batches})>? _stream;

  // StreamBuilder ở GỐC màn; tạo lại luồng khi đổi cửa hàng.
  Stream<({List<Purchase> purchases, Map<String, Batch> batches})> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchList(storeId);
    }
    return _stream!;
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _editBatches(Purchase p) async {
    final ids = await pickPurchaseBatches(
      context,
      storeId: p.storeId,
      initial: p.batchIds,
      title: 'Phiếu này cho đợt nào?',
      confirmLabel: 'Lưu',
    );
    if (ids == null) return;
    try {
      await _repo.setBatches(p.id, ids);
      _snack('Đã đổi các đợt của phiếu');
    } on StateError catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _delete(Purchase p) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa phiếu đi chợ?',
      message: 'Xóa phiếu ${p.purchasedAtText} (${p.items.length} món · ${formatVnd(p.total)}). Không hoàn tác được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!ok) return;
    await _repo.delete(p.id);
    _snack('Đã xóa phiếu');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Phiếu đi chợ')),
      body: store == null
          ? const SizedBox.shrink()
          : StreamBuilder(
              stream: _streamFor(store.storeId),
              builder: (context, snapshot) {
                final data = snapshot.data;
                if (data == null) return const Center(child: CircularProgressIndicator());
                if (data.purchases.isEmpty) {
                  return const CatalogEmptyState(
                    icon: Icons.shopping_cart_outlined,
                    message: 'Chưa có phiếu đi chợ nào.\nMở 1 đợt bánh → bấm "Đi chợ" để bắt đầu.',
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                  children: [
                    for (final p in data.purchases)
                      _PurchaseCard(
                        purchase: p,
                        batches: [for (final id in p.batchIds) ?data.batches[id]],
                        onOpen: () => context.push('/purchases/${p.id}'),
                        onEditBatches: () => _editBatches(p),
                        onDelete: () => _delete(p),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _PurchaseCard extends StatelessWidget {
  const _PurchaseCard({
    required this.purchase,
    required this.batches,
    required this.onOpen,
    required this.onEditBatches,
    required this.onDelete,
  });

  final Purchase purchase;
  final List<Batch> batches;
  final VoidCallback onOpen;
  final VoidCallback onEditBatches;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      purchase.purchasedAtText,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final b in batches) BatchColorChip(b)]),
                    const SizedBox(height: 6),
                    Text(
                      '${purchase.items.length} món · ${formatVnd(purchase.total)}',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (purchase.note?.isNotEmpty ?? false)
                      Text(purchase.note!, style: const TextStyle(fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Thêm',
                onSelected: (v) => v == 'batches' ? onEditBatches() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'batches', child: Text('Sửa các đợt của phiếu')),
                  PopupMenuItem(value: 'delete', child: Text('Xóa phiếu')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
