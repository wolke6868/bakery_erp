import 'package:supabase_flutter/supabase_flutter.dart';

/// Đổi lỗi đăng nhập/đăng ký thành câu tiếng Việt dễ hiểu.
String authErrorMessage(Object error) {
  if (error is AuthRetryableFetchException) {
    final status = int.tryParse(error.statusCode ?? '');
    if (status != null && status >= 500) {
      return 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau ít phút.';
    }
    return 'Không kết nối được máy chủ. Hãy kiểm tra mạng rồi thử lại.';
  }

  if (error is AuthException) {
    switch (error.code) {
      case 'invalid_credentials':
        return 'Email hoặc mật khẩu không đúng.';
      case 'user_already_exists':
      case 'email_exists':
        return 'Email này đã có người dùng. Hãy đăng nhập hoặc dùng email khác.';
      case 'weak_password':
        return 'Mật khẩu quá yếu. Hãy dùng ít nhất 8 ký tự.';
      case 'email_address_invalid':
        return 'Email không hợp lệ.';
      case 'email_not_confirmed':
        return 'Email chưa được xác nhận.';
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return 'Bạn thử quá nhiều lần. Hãy đợi một lát rồi thử lại.';
      case 'signup_disabled':
        return 'Hiện chưa cho phép đăng ký tài khoản mới.';
      case 'user_banned':
        return 'Tài khoản này đã bị khóa.';
      case 'validation_failed':
        return 'Thông tin nhập chưa hợp lệ.';
    }
    // Máy chủ cũ không gửi mã lỗi: đoán theo nội dung.
    final message = error.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'Email hoặc mật khẩu không đúng.';
    }
    if (message.contains('already registered')) {
      return 'Email này đã có người dùng. Hãy đăng nhập hoặc dùng email khác.';
    }
    if (message.contains('password')) {
      return 'Mật khẩu chưa hợp lệ. Hãy dùng ít nhất 8 ký tự.';
    }
    return 'Có lỗi xảy ra: ${error.message}';
  }

  return 'Có lỗi xảy ra. Vui lòng thử lại.';
}
