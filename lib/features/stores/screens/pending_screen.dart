import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_repository.dart';
import '../data/store_session.dart';
import '../widgets/store_scaffold.dart';
import 'start_screen.dart';

/// Chưa có cửa hàng đã duyệt, đang chờ chủ quán duyệt.
/// Được duyệt → dữ liệu đồng bộ về → tự chuyển vào cửa hàng (không cần tải lại).
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StoreScaffold(
      title: 'Đang chờ duyệt',
      auth: auth,
      session: session,
      children: [
        Icon(Icons.hourglass_top, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          'Đang chờ chủ quán duyệt',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        for (final m in session.pending)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.storefront),
              title: Text(m.storeName, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Đã gửi yêu cầu tham gia'),
            ),
          ),
        const Text(
          'Khi chủ quán bấm Duyệt, app sẽ tự vào cửa hàng. '
          'Bạn có thể để màn hình này mở.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        RejectedNotices(session: session),
        const SizedBox(height: 16),
        WideButton(
          icon: Icons.group_add,
          label: 'Tham gia bằng mã khác',
          outlined: true,
          onPressed: () => context.push('/stores/join'),
        ),
        const SizedBox(height: 12),
        WideButton(
          icon: Icons.add_business,
          label: 'Tạo cửa hàng mới',
          outlined: true,
          onPressed: () => context.push('/stores/create'),
        ),
      ],
    );
  }
}
