import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_version.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/widgets/logout_button.dart';
import '../../stores/data/store_session.dart';
import '../../stores/widgets/pending_members_count.dart';
import '../../stores/widgets/store_switcher.dart';

/// Tab "Menu & Cài đặt": đọc dữ liệu rồi đưa cho [SettingsView] vẽ.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    try {
      await logoutWithWarning(context, widget.auth);
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final store = widget.session.current;
        if (store == null) return const SizedBox.shrink();

        Widget view(int pendingCount) => SettingsView(
              displayName: widget.auth.displayName,
              email: widget.auth.email,
              isOwner: store.isOwner,
              pendingCount: pendingCount,
              canSwitchStore: widget.session.approved.length >= 2,
              versionLabel: AppVersion.label,
              loggingOut: _loggingOut,
              onMembers: () => context.push('/members'),
              onIngredients: () => context.push('/settings/ingredients'),
              onProducts: () => context.push('/settings/products'),
              onToppings: () => context.push('/settings/toppings'),
              onReports: () => context.push('/settings/reports'),
              onSwitchStore: () => showStoreSwitcher(context, widget.session),
              onAddStore: () => context.push('/stores/add'),
              onLogout: _logout,
            );

        if (!store.isOwner) return view(0);
        return PendingMembersCount(
          storeId: store.storeId,
          builder: (context, count) => view(count),
        );
      },
    );
  }
}

/// Giao diện tab "Menu & Cài đặt" (chỉ nhận dữ liệu, không tự đọc database).
class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.displayName,
    required this.email,
    required this.isOwner,
    required this.pendingCount,
    required this.canSwitchStore,
    required this.versionLabel,
    required this.loggingOut,
    required this.onMembers,
    required this.onIngredients,
    required this.onProducts,
    required this.onToppings,
    required this.onReports,
    required this.onSwitchStore,
    required this.onAddStore,
    required this.onLogout,
  });

  final String displayName;
  final String email;
  final bool isOwner;
  final int pendingCount;
  final bool canSwitchStore;
  final String versionLabel;
  final bool loggingOut;
  final VoidCallback onMembers;
  final VoidCallback onIngredients;
  final VoidCallback onProducts;
  final VoidCallback onToppings;
  final VoidCallback onReports;
  final VoidCallback onSwitchStore;
  final VoidCallback onAddStore;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        const _SectionHeader('Danh mục'),
        ListTile(
          leading: const Icon(Icons.cake),
          title: const Text('Bánh'),
          subtitle: const Text('Giá bán và công thức'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onProducts,
        ),
        ListTile(
          leading: const Icon(Icons.egg),
          title: const Text('Nguyên liệu'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onIngredients,
        ),
        ListTile(
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('Topping'),
          subtitle: const Text('Giá cộng thêm, dùng cho mọi bánh'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onToppings,
        ),
        const Divider(),
        const _SectionHeader('Báo cáo'),
        ListTile(
          leading: const Icon(Icons.bar_chart),
          title: const Text('Báo cáo tháng'),
          subtitle: const Text('Doanh thu, lời / lỗ, bánh bán chạy'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onReports,
        ),
        const Divider(),
        const _SectionHeader('Cửa hàng'),
        if (isOwner)
          ListTile(
            leading: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              child: const Icon(Icons.people),
            ),
            title: const Text('Thành viên'),
            subtitle: pendingCount > 0 ? Text('$pendingCount người chờ duyệt') : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: onMembers,
          ),
        ListTile(
          leading: const Icon(Icons.swap_horiz),
          title: const Text('Đổi cửa hàng'),
          subtitle: canSwitchStore ? null : const Text('Bạn đang ở 1 cửa hàng'),
          trailing: const Icon(Icons.chevron_right),
          enabled: canSwitchStore,
          onTap: onSwitchStore,
        ),
        ListTile(
          leading: const Icon(Icons.add_business),
          title: const Text('Tạo / tham gia cửa hàng khác'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onAddStore,
        ),
        const Divider(),
        const _SectionHeader('Tài khoản'),
        ListTile(
          leading: const Icon(Icons.account_circle),
          title: Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(email, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        ListTile(
          leading: Icon(Icons.logout, color: theme.colorScheme.error),
          title: Text(
            loggingOut ? 'Đang đăng xuất…' : 'Đăng xuất',
            style: TextStyle(color: theme.colorScheme.error),
          ),
          enabled: !loggingOut,
          onTap: onLogout,
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Phiên bản: $versionLabel',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
