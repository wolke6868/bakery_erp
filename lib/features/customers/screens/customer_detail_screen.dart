import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/open_url.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../data/customer_repository.dart';
import '../models/customer.dart';

/// Chi tiết khách: thông tin, Gọi điện / Zalo, lịch sử đơn (Giai đoạn 3),
/// Ngừng dùng / Dùng lại, Xóa (chỉ khi chưa có đơn).
class CustomerDetailScreen extends StatelessWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  static const _repo = CustomerRepository();

  Future<void> _toggleActive(BuildContext context, Customer customer) async {
    await _repo.setActive(customer.id, active: !customer.isActive);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            customer.isActive ? 'Đã ngừng dùng "${customer.name}"' : 'Đã dùng lại "${customer.name}"',
          ),
        ),
      );
    }
  }

  Future<void> _delete(BuildContext context, Customer customer) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Xóa khách "${customer.name}"?',
      message: 'Khách hàng sẽ bị xóa hẳn và không khôi phục được.',
      confirmLabel: 'Xóa',
      destructive: true,
    );
    if (!confirmed) return;
    await _repo.delete(customer.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa khách "${customer.name}"')),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repo.watchOne(customerId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final customer = snapshot.data;
        if (customer == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const CatalogEmptyState(
              icon: Icons.person_off_outlined,
              message: 'Không tìm thấy khách hàng này (có thể đã bị xóa).',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('Khách hàng'),
            actions: [
              IconButton(
                tooltip: 'Sửa',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/customers/${customer.id}/edit'),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _buildBody(context, customer),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, Customer customer) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          customer.name,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (!customer.isActive) ...[
          const SizedBox(height: 4),
          const Align(alignment: Alignment.centerLeft, child: InactiveChip()),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: customer.hasPhone ? () => callPhone(customer.phone!) : null,
                icon: const Icon(Icons.call),
                label: const Text('Gọi điện'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: customer.hasPhone ? () => openZalo(customer.phone!) : null,
                icon: const Icon(Icons.chat),
                label: const Text('Mở Zalo'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        InfoRow(icon: Icons.phone, label: 'Số điện thoại', value: formatVnPhone(customer.phone)),
        InfoRow(icon: Icons.place, label: 'Địa chỉ', value: customer.address),
        InfoRow(icon: Icons.notes, label: 'Ghi chú', value: customer.note),
        const SectionTitle('Lịch sử đơn hàng'),
        Text(
          'Sắp có (Giai đoạn 3 – Đơn hàng).',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 32),
        StreamBuilder(
          stream: _repo.watchOrderCount(customer.id),
          builder: (context, snapshot) {
            final orders = snapshot.data;
            return ActiveDeleteSection(
              isActive: customer.isActive,
              usageCount: orders,
              inUseHint: 'Khách đã có ${orders ?? 0} đơn hàng nên không xóa được. '
                  'Hãy chọn "Ngừng dùng" để ẩn khách khỏi danh sách.',
              onToggleActive: () => _toggleActive(context, customer),
              onDelete: () => _delete(context, customer),
            );
          },
        ),
      ],
    );
  }
}
