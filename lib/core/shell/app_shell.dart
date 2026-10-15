import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/stores/data/store_session.dart';
import '../../features/stores/widgets/pending_members_count.dart';
import '../../features/stores/widgets/store_switcher.dart';
import '../widgets/sync_rejections.dart';
import '../widgets/sync_status_icon.dart';

/// Khung app chính 4 tab (go_router StatefulShellRoute.indexedStack: mỗi tab giữ
/// nguyên vị trí cuộn và dữ liệu khi chuyển tab). Đọc dữ liệu rồi đưa cho [AppShellView].
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.session, required this.navigationShell});

  final StoreSession session;
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final store = session.current;
        if (store == null) {
          // Vừa đổi / mất cửa hàng: điều hướng sẽ tự chuyển màn.
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        Widget view(int pendingCount) => AppShellView(
              storeName: store.storeName,
              canSwitchStore: session.approved.length >= 2,
              onTapStore: () => showStoreSwitcher(context, session),
              actions: const [SyncStatusIcon()],
              banner: const SyncRejectionBanner(),
              currentIndex: navigationShell.currentIndex,
              onSelectTab: (index) => navigationShell.goBranch(
                index,
                // Bấm lại tab đang mở → về màn đầu của tab đó.
                initialLocation: index == navigationShell.currentIndex,
              ),
              settingsBadge: pendingCount,
              body: navigationShell,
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

/// Giao diện khung 4 tab (chỉ nhận dữ liệu, không tự đọc database).
class AppShellView extends StatelessWidget {
  const AppShellView({
    super.key,
    required this.storeName,
    required this.canSwitchStore,
    required this.onTapStore,
    required this.actions,
    required this.banner,
    required this.currentIndex,
    required this.onSelectTab,
    required this.settingsBadge,
    required this.body,
  });

  final String storeName;
  final bool canSwitchStore;
  final VoidCallback onTapStore;
  final List<Widget> actions;
  final Widget banner;
  final int currentIndex;
  final ValueChanged<int> onSelectTab;

  /// Số người chờ duyệt (chấm đỏ trên tab Menu & Cài đặt). 0 = không hiện.
  final int settingsBadge;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            storeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (canSwitchStore) const Icon(Icons.arrow_drop_down),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: canSwitchStore
            ? InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTapStore,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: title,
                ),
              )
            : Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: title),
        actions: actions,
      ),
      body: Column(
        children: [
          banner,
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: onSelectTab,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Đơn hàng',
          ),
          const NavigationDestination(
            icon: Icon(Icons.bakery_dining_outlined),
            selectedIcon: Icon(Icons.bakery_dining),
            label: 'Đợt bánh',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_alt_outlined),
            selectedIcon: Icon(Icons.people_alt),
            label: 'Khách hàng',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: settingsBadge > 0,
              label: Text('$settingsBadge'),
              child: const Icon(Icons.menu),
            ),
            selectedIcon: Badge(
              isLabelVisible: settingsBadge > 0,
              label: Text('$settingsBadge'),
              child: const Icon(Icons.menu_open),
            ),
            label: 'Menu & Cài đặt',
          ),
        ],
      ),
    );
  }
}
