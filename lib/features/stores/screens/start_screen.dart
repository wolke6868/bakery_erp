import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_repository.dart';
import '../data/store_session.dart';
import '../widgets/store_scaffold.dart';

/// Chưa có cửa hàng nào đã duyệt và không có yêu cầu đang chờ.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StoreScaffold(
      title: 'Bắt đầu',
      auth: auth,
      session: session,
      children: [
        Icon(Icons.storefront, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          'Xin chào ${auth.displayName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Bạn chưa thuộc cửa hàng nào. Hãy tạo cửa hàng mới, hoặc nhập mã do chủ quán gửi.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        RejectedNotices(session: session),
        const SizedBox(height: 16),
        WideButton(
          icon: Icons.add_business,
          label: 'Tạo cửa hàng mới',
          onPressed: () => context.push('/stores/create'),
        ),
        const SizedBox(height: 12),
        WideButton(
          icon: Icons.group_add,
          label: 'Tham gia bằng mã cửa hàng',
          outlined: true,
          onPressed: () => context.push('/stores/join'),
        ),
      ],
    );
  }
}

/// Báo các yêu cầu bị từ chối / đã bị cho nghỉ (cho nhập mã khác).
class RejectedNotices extends StatelessWidget {
  const RejectedNotices({super.key, required this.session});

  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lines = [
      for (final m in session.rejected)
        'Cửa hàng "${m.storeName}" đã từ chối yêu cầu tham gia của bạn.',
      for (final m in session.removed) 'Bạn đã được cho nghỉ ở cửa hàng "${m.storeName}".',
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $line', style: TextStyle(color: colors.onErrorContainer)),
            ),
          Text(
            'Bạn có thể nhập mã cửa hàng khác, hoặc xin vào lại bằng mã cũ.',
            style: TextStyle(color: colors.onErrorContainer),
          ),
        ],
      ),
    );
  }
}
