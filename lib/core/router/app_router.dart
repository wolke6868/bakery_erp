import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/welcome_screen.dart';
import '../../features/spike_offline/spike_screens.dart';

/// Điều hướng của app.
/// - Chưa đăng nhập → /login (hoặc /register).
/// - Đã đăng nhập → / (màn tạm "Xin chào").
/// Tự chạy lại mỗi khi trạng thái đăng nhập đổi.
GoRouter createRouter(AuthRepository auth) {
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
      GoRoute(path: '/', builder: (context, state) => WelcomeScreen(auth: auth)),
      // TẠM: bản thử ghi chú offline (xóa ở bước 1.7).
      GoRoute(path: '/spike', builder: (context, state) => const SpikeNotesScreen()),
    ],
  );
}
