import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_database.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/widgets/debug_info_panel.dart';
import '../../auth/widgets/logout_button.dart';
import '../data/store_session.dart';
import '../widgets/store_scaffold.dart';

/// Màn chính TẠM khi đang làm việc ở một cửa hàng. Màn chính thật (4 tab) làm ở bước sau.
class StoreHomeScreen extends StatefulWidget {
  const StoreHomeScreen({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  State<StoreHomeScreen> createState() => _StoreHomeScreenState();
}

class _StoreHomeScreenState extends State<StoreHomeScreen> {
  bool _busy = false;

  Future<void> _logout() async {
    setState(() => _busy = true);
    try {
      await logoutWithWarning(context, widget.auth);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = widget.session.current!;
    return StoreScaffold(
      title: store.storeName,
      auth: widget.auth,
      session: widget.session,
      children: [
        Icon(Icons.bakery_dining, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          'Xin chào ${widget.auth.displayName} – ${store.storeName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          store.isOwner ? 'Chủ quán' : 'Nhân viên',
          textAlign: TextAlign.center,
        ),
        for (final m in widget.session.pending)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Đang chờ duyệt vào: ${m.storeName}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 24),
        if (store.isOwner) ...[
          _MembersButton(storeId: store.storeId),
          const SizedBox(height: 12),
        ],
        if (widget.session.approved.length >= 2) ...[
          WideButton(
            icon: Icons.swap_horiz,
            label: 'Đổi cửa hàng',
            outlined: true,
            onPressed: () => widget.session.selectStore(null),
          ),
          const SizedBox(height: 12),
        ],
        WideButton(
          icon: Icons.add_business,
          label: 'Tạo / tham gia cửa hàng khác',
          outlined: true,
          onPressed: () => context.push('/stores/add'),
        ),
        const SizedBox(height: 12),
        // TẠM: lối vào bản thử ghi chú để test offline (xóa ở bước 1.7).
        WideButton(
          icon: Icons.edit_note,
          label: 'Bản thử ghi chú (tạm)',
          outlined: true,
          onPressed: () => context.push('/spike'),
        ),
        const SizedBox(height: 12),
        WideButton(
          icon: Icons.logout,
          label: _busy ? 'Đang đăng xuất…' : 'Đăng xuất',
          onPressed: _busy ? null : _logout,
        ),
        const SizedBox(height: 24),
        // TẠM: xóa ở bước 1.7.
        const DebugInfoPanel(),
      ],
    );
  }
}

/// Nút "Thành viên" có chấm đỏ = số người đang chờ duyệt.
class _MembersButton extends StatelessWidget {
  const _MembersButton({required this.storeId});

  final String storeId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: appDb.watch(
        "SELECT count(*) AS n FROM store_members WHERE store_id = ? AND status = 'pending'",
        parameters: [storeId],
      ),
      builder: (context, snapshot) {
        final count = (snapshot.data?.firstOrNull?['n'] as int?) ?? 0;
        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => context.push('/members'),
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.people),
            ),
            label: Text(count > 0 ? 'Thành viên ($count người chờ duyệt)' : 'Thành viên'),
          ),
        );
      },
    );
  }
}
