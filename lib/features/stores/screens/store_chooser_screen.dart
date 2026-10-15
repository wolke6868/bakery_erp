import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_repository.dart';
import '../data/store_session.dart';
import '../widgets/store_scaffold.dart';

/// Có từ 2 cửa hàng đã duyệt: chọn cửa hàng đang làm việc.
class StoreChooserScreen extends StatelessWidget {
  const StoreChooserScreen({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StoreScaffold(
      title: 'Chọn cửa hàng',
      auth: auth,
      session: session,
      children: [
        Text(
          'Bạn đang làm việc ở cửa hàng nào?',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        for (final m in session.approved)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              minTileHeight: 64,
              leading: const Icon(Icons.storefront),
              title: Text(m.storeName, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(m.isOwner ? 'Chủ quán' : 'Nhân viên'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => session.selectStore(m.storeId),
            ),
          ),
        for (final m in session.pending)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              enabled: false,
              leading: const Icon(Icons.hourglass_top),
              title: Text(m.storeName),
              subtitle: const Text('Đang chờ chủ quán duyệt'),
            ),
          ),
        const SizedBox(height: 12),
        WideButton(
          icon: Icons.add_business,
          label: 'Tạo / tham gia cửa hàng khác',
          outlined: true,
          onPressed: () => context.push('/stores/add'),
        ),
      ],
    );
  }
}
