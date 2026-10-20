import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/phone.dart';
import '../../../core/widgets/catalog/catalog_list.dart';
import '../../stores/data/store_session.dart';
import '../data/customer_repository.dart';
import '../models/customer.dart';

/// Tab Khách hàng: tìm (không cần dấu, theo tên hoặc SĐT) + lọc Đang dùng / Đã ngừng
/// + nút "+" để thêm. Theo mẫu chuẩn màn danh mục (CLAUDE.md 3.3).
class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key, required this.session});

  final StoreSession session;

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  static const _repo = CustomerRepository();

  String? _storeId;
  Stream<List<Customer>>? _stream;

  /// Tạo lại luồng dữ liệu khi đổi cửa hàng.
  Stream<List<Customer>> _streamFor(String storeId) {
    if (storeId != _storeId || _stream == null) {
      _storeId = storeId;
      _stream = _repo.watchAll(storeId);
    }
    return _stream!;
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.session.current;
    if (store == null) return const SizedBox.shrink();

    return CatalogList<Customer>(
      stream: _streamFor(store.storeId),
      nameOf: (c) => c.name,
      isActiveOf: (c) => c.isActive,
      searchTextsOf: (c) => [c.name],
      searchPhonesOf: (c) => [c.phone],
      entityLabel: 'khách',
      searchHint: 'Tìm theo tên hoặc số điện thoại',
      emptyIcon: Icons.people_alt_outlined,
      onAdd: () => context.push('/customers/new'),
      itemBuilder: (context, c) => CatalogTile(
        name: c.name,
        isActive: c.isActive,
        subtitle: [
          if (c.hasPhone) formatVnPhone(c.phone),
          if (c.address != null && c.address!.isNotEmpty) c.address!,
        ].join(' · '),
        onTap: () => context.push('/customers/${c.id}'),
      ),
    );
  }
}
