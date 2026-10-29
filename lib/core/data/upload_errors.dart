// Phân loại lỗi khi gửi thay đổi lên server (dùng trong SupabaseConnector).
// Hàm thuần, không phụ thuộc mạng / database → có unit test
// (test/core/data/upload_errors_test.dart).
//
// Quy tắc (CLAUDE.md 3.2): KHÔNG BAO GIỜ để 1 thay đổi làm kẹt cả hàng đợi.
// - retry   : lỗi tạm thời (mạng, server 5xx, token hết hạn 401, quá tải 408/429)
//             → giữ thay đổi, PowerSync tự thử lại sau. Không mất dữ liệu.
// - rejected: server từ chối DỮ LIỆU (4xx, mã PGRST…, lỗi Postgres 22/23/42…,
//             trigger BK…) → ghi vào sync_rejections, đi tiếp.
// - unknown : lỗi lạ (không chắc tạm thời hay do dữ liệu) → thử lại, nhưng nếu cùng
//             1 thay đổi gặp cùng 1 lỗi quá [maxSameFailures] lần liên tiếp thì coi là
//             bị từ chối (RepeatedFailureGuard).

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

enum UploadErrorKind { retry, rejected, unknown }

/// Phân loại 1 lỗi khi gửi.
UploadErrorKind classifyUploadError(Object error) {
  if (error is PostgrestException) return _classifyPostgrest(error.code ?? '');
  // Không làm mới được token (mất mạng) hoặc phiên hết hạn → thử lại sau khi có phiên mới.
  if (error is AuthException) return UploadErrorKind.retry;
  if (error is TimeoutException) return UploadErrorKind.retry;
  if (isNetworkError(error)) return UploadErrorKind.retry;
  return UploadErrorKind.unknown;
}

/// Lỗi mạng (mất kết nối, không tới được server). Nhận diện theo nội dung lỗi vì
/// tên lớp bị rút gọn khi build web release.
bool isNetworkError(Object error) {
  final text = error.toString();
  const markers = [
    'ClientException',
    'SocketException',
    'Failed to fetch',
    'XMLHttpRequest',
    'NetworkError',
    'Connection closed',
    'Connection refused',
    'Connection reset',
    'HandshakeException',
  ];
  return markers.any(text.contains);
}

UploadErrorKind _classifyPostgrest(String code) {
  // Server trả trang lỗi không phải JSON → code là mã HTTP (ví dụ "502", "400").
  final http = int.tryParse(code);
  if (code.length == 3 && http != null) {
    if (http >= 500) return UploadErrorKind.retry; // server lỗi tạm thời
    if (http == 401 || http == 408 || http == 429) return UploadErrorKind.retry; // token / quá tải
    return UploadErrorKind.rejected; // 4xx khác (kể cả 400 không có mã Postgres)
  }

  // Lỗi của PostgREST: PGRST0xx = không kết nối được database (503),
  // PGRST301/302/303 = token JWT hết hạn / sai (401) → thử lại.
  // Các mã PGRST khác (1xx yêu cầu sai, 2xx không có cột/bảng trong schema...) → từ chối.
  if (code.startsWith('PGRST')) {
    if (code.startsWith('PGRST0') || code.startsWith('PGRST3')) return UploadErrorKind.retry;
    return UploadErrorKind.rejected;
  }

  // Mã lỗi Postgres (5 ký tự). Các nhóm tạm thời → thử lại:
  // 08 kết nối, 40 xung đột giao dịch, 53 thiếu tài nguyên, 57 timeout/bảo trì,
  // 58 lỗi hệ thống, XX lỗi nội bộ.
  const retryClasses = {'08', '40', '53', '57', '58', 'XX'};
  if (code.length >= 2 && retryClasses.contains(code.substring(0, 2))) {
    return UploadErrorKind.retry;
  }

  // Còn lại (22 dữ liệu sai, 23 vi phạm ràng buộc, 42501 RLS, 42703 thiếu cột,
  // P0001 / BK… trigger báo lỗi, hoặc không có mã) → server từ chối dữ liệu.
  return UploadErrorKind.rejected;
}

/// Mã lỗi để ghi vào sync_rejections.
String uploadErrorCode(Object error) {
  if (error is PostgrestException) return error.code ?? 'HTTP';
  return 'APP_ERROR';
}

/// Lời nhắn lỗi để ghi vào sync_rejections.
String uploadErrorMessage(Object error) {
  if (error is PostgrestException) {
    final details = error.details;
    return [error.message, if (details != null && '$details'.isNotEmpty) '$details'].join(' – ');
  }
  return error.toString();
}

/// Đếm số lần liên tiếp cùng 1 thay đổi gặp cùng 1 lỗi (lỗi loại unknown).
/// Quá [maxSameFailures] lần → bỏ cuộc (ghi là bị từ chối) để hàng đợi đi tiếp.
class RepeatedFailureGuard {
  RepeatedFailureGuard({this.maxSameFailures = 5});

  final int maxSameFailures;
  String? _key;
  String? _signature;
  int _count = 0;

  /// Ghi nhận 1 lần thất bại của thay đổi [key] với lỗi [signature].
  /// Trả về true nếu đã thất bại đủ [maxSameFailures] lần liên tiếp → nên bỏ cuộc.
  bool recordFailure(String key, String signature) {
    if (key == _key && signature == _signature) {
      _count++;
    } else {
      _key = key;
      _signature = signature;
      _count = 1;
    }
    return _count >= maxSameFailures;
  }

  /// Số lần liên tiếp hiện tại (để ghi log).
  int get count => _count;

  /// Gửi thành công hoặc đã xử lý xong → đếm lại từ đầu.
  void reset() {
    _key = null;
    _signature = null;
    _count = 0;
  }
}
