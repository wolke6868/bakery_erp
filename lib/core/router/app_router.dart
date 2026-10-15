import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/spike_offline/spike_screens.dart';
import '../../features/stores/data/store_session.dart';
import '../../features/stores/screens/add_store_screen.dart';
import '../../features/stores/screens/create_store_screen.dart';
import '../../features/stores/screens/join_store_screen.dart';
import '../../features/stores/screens/members_screen.dart';
import '../../features/stores/screens/store_gate.dart';

/// Điều hướng của app.
/// - Chưa đăng nhập → /login (hoặc /register).
/// - Đã đăng nhập → / : StoreGate tự chọn màn (Bắt đầu / Chờ duyệt / Chọn cửa hàng / Màn chính).
/// Tự chạy lại mỗi khi trạng thái đăng nhập đổi.
GoRouter createRouter(AuthRepository auth, StoreSession session) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) {
      final onAuthPage =
          state.matchedLocation == '/login' || state.matchedLocation == '/register';
      if (!auth.isLoggedIn) return onAuthPage ? null : '/login';
      if (onAuthPage) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => LoginScreen(auth: auth)),
      GoRoute(path: '/register', builder: (context, state) => RegisterScreen(auth: auth)),
      GoRoute(
        path: '/',
        builder: (context, state) => StoreGate(auth: auth, session: session),
      ),
      GoRoute(path: '/stores/add', builder: (context, state) => const AddStoreScreen()),
      GoRoute(
        path: '/stores/create',
        builder: (context, state) => CreateStoreScreen(session: session),
      ),
      GoRoute(path: '/stores/join', builder: (context, state) => const JoinStoreScreen()),
      GoRoute(path: '/members', builder: (context, state) => MembersScreen(session: session)),
      // TẠM: bản thử ghi chú offline (xóa ở bước 1.7).
      GoRoute(path: '/spike', builder: (context, state) => const SpikeNotesScreen()),
    ],
  );
}
