import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_database.dart';
import 'auth_error_messages.dart';

/// Lỗi đăng nhập/đăng ký đã đổi sang câu tiếng Việt.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Đăng ký, đăng nhập, đăng xuất. Báo cho điều hướng mỗi khi trạng thái đăng nhập đổi.
///
/// OFFLINE: phiên đã lưu trên máy được giữ khi mất mạng hoặc không làm mới
/// được token. Chỉ mất phiên khi người dùng đăng xuất, hoặc server báo phiên
/// không còn hợp lệ (thư viện Supabase tự xử lý đúng như vậy).
class AuthRepository extends ChangeNotifier {
  AuthRepository(this._auth) {
    _wasLoggedIn = isLoggedIn;
    _subscription = _auth.onAuthStateChange.listen(
      (_) => _onAuthChanged(),
      // Lỗi làm mới token do mất mạng: KHÔNG đăng xuất, chỉ bỏ qua.
      onError: (_) {},
    );
  }

  final GoTrueClient _auth;
  late final StreamSubscription<AuthState> _subscription;
  late bool _wasLoggedIn;

  bool get isLoggedIn => _auth.currentSession != null;

  /// Tên hiển thị (lưu trong phiên nên xem được cả khi offline).
  String get displayName {
    final user = _auth.currentUser;
    final name = (user?.userMetadata?['display_name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) return name;
    return user?.email?.split('@').first ?? '';
  }

  String get email => _auth.currentUser?.email ?? '';

  /// id người đang đăng nhập (lưu vào orders.created_by).
  String? get userId => _auth.currentUser?.id;

  void _onAuthChanged() {
    if (isLoggedIn != _wasLoggedIn) {
      _wasLoggedIn = isLoggedIn;
      notifyListeners();
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: password);
    } catch (e) {
      throw AuthFailure(authErrorMessage(e));
    }
  }

  Future<void> signUp({
    required String displayName,
    required String email,
    required String password,
  }) async {
    final AuthResponse response;
    try {
      response = await _auth.signUp(
        email: email.trim(),
        password: password,
        // Trigger handle_new_user (migration 0001) lấy tên này để tạo profiles.
        data: {'display_name': displayName.trim()},
      );
    } catch (e) {
      throw AuthFailure(authErrorMessage(e));
    }
    if (response.session == null) {
      // Chỉ xảy ra nếu Supabase bật lại xác nhận email.
      throw const AuthFailure(
        'Đã tạo tài khoản nhưng cần xác nhận email trước khi đăng nhập.',
      );
    }
  }

  /// Số thay đổi trên máy chưa gửi lên server.
  Future<int> pendingChanges() => pendingChangesCount();

  /// Đăng xuất và xóa dữ liệu trên máy.
  Future<void> signOutAndClear() => signOutAndClearLocalData();

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
