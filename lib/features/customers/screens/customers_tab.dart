import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/phone.dart';
import '../../../core/utils/vietnamese_text.dart';
import '../../../core/widgets/catalog/catalog_widgets.dart';
import '../../../core/widgets/catalog/search_filter_bar.dart';
import '../../stores/data/store_session.dart';
import '../data/customer_repository.dart';
import '../models/customer.dart';

/// Tab Khách hàng: tìm (không cần dấu, theo tên hoặc SĐT) + lọc Đang dùng / Đã ngừng
/// + nút "+" để thêm. MẪU CHUẨN cho các màn danh mục (CLAUDE.md 3.3).
class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key, required this.session});

  final StoreSession session;

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  static const _repo = CustomerRepository();

  final _search = TextEditingController();
  ActiveFilter _filter = ActiveFilter.active;
  String? _storeId;
  Stream<List<Customer>>? _stream;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Tạo lại luồng dữ liệu khi đổi cửa hàng.
  Stream<List<Customer>> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchAll(storeId);
    }
    return _stream!;
  }

  List<Customer> _visible(List<Customer> all) {
    final query = _search.text;
    return all
        .where((c) => _filter.matches(c.isActive))
        .where((c) => matchesSearch(query, texts: [c.name], phones: [c.phone]))
        .toList()
      ..sort((a, b) => compareVietnamese(a.name, b.name));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    if (store == null) return const SizedBox.shrink();

    return Scaffold(
      body: Column(
        children: [
          SearchFilterBar(
            controller: _search,
            hintText: 'Tìm theo tên hoặc số điện thoại',
            filter: _filter,
            onFilterChanged: (f) => setState(() => _filter = f),
            onChanged: (_) => setState(() {}),
          ),
          Expanded(
            child: StreamBuilder(
              stream: _streamFor(store.storeId),
              builder: (context, snapshot) {
                final all = snapshot.data;
                if (all == null) return const Center(child: CircularProgressIndicator());
                final visible = _visible(all);
                if (visible.isEmpty) {
                  return CatalogEmptyState(
                    icon: Icons.people_alt_outlined,
                    message: _emptyMessage(all),
                  );
                }
                return ListView.separated(
                  // Chừa chỗ để nút "+" không che dòng cuối.
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                  itemBuilder: (context, i) => _CustomerTile(customer: visible[i]),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm khách hàng',
        onPressed: () => context.push('/customers/new'),
        child: const Icon(Icons.add),
      ),
    );
  }

  String _emptyMessage(List<Customer> all) {
    if (_search.text.trim().isNotEmpty) return 'Không tìm thấy khách phù hợp.';
    if (_filter == ActiveFilter.inactive) return 'Không có khách nào đã ngừng.';
    if (all.isEmpty) return 'Chưa có khách hàng nào.\nBấm nút + để thêm.';
    return 'Không có khách nào đang dùng.';
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.customer});

  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      if (customer.hasPhone) formatVnPhone(customer.phone),
      if (customer.address != null && customer.address!.isNotEmpty) customer.address!,
    ].join(' · ');
    return ListTile(
      minTileHeight: 64,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Text(
          customer.name.trim().isEmpty ? '?' : customer.name.trim()[0].toUpperCase(),
          style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              customer.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (!customer.isActive) ...[const SizedBox(width: 8), const InactiveChip()],
        ],
      ),
      subtitle: details.isEmpty
          ? null
          : Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/customers/${customer.id}'),
    );
  }
}
