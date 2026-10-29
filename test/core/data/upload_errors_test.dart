// Test GIỮ LẠI: phân loại lỗi khi gửi thay đổi lên server (lib/core/data/upload_errors.dart).
// Sai phân loại = hoặc mất dữ liệu (lỗi tạm thời bị coi là từ chối),
// hoặc kẹt cả hàng đợi (lỗi dữ liệu bị thử lại mãi).
import 'dart:async';

import 'package:bakery_erp/core/data/upload_errors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException pg(String? code, [String message = 'lỗi']) =>
    PostgrestException(message: message, code: code);

/// Giống lỗi mạng của package:http trên web.
class ClientException implements Exception {
  ClientException(this.message);
  final String message;
  @override
  String toString() => 'ClientException: $message';
}

void main() {
  group('thử lại (lỗi tạm thời – không được mất dữ liệu)', () {
    for (final code in ['500', '502', '503', '504', '401', '408', '429']) {
      test('HTTP $code', () => expect(classifyUploadError(pg(code)), UploadErrorKind.retry));
    }
    for (final code in ['PGRST000', 'PGRST001', 'PGRST002', 'PGRST301', 'PGRST302', 'PGRST303']) {
      test('PostgREST $code (mất kết nối database / token)', () {
        expect(classifyUploadError(pg(code)), UploadErrorKind.retry);
      });
    }
    for (final code in ['08006', '40001', '40P01', '53300', '57014', '58000', 'XX000']) {
      test('Postgres $code (tạm thời)', () => expect(classifyUploadError(pg(code)), UploadErrorKind.retry));
    }
    test('mất mạng (ClientException: XMLHttpRequest error)', () {
      expect(classifyUploadError(ClientException('XMLHttpRequest error.')), UploadErrorKind.retry);
    });
    test('mất mạng (Failed to fetch)', () {
      expect(classifyUploadError(Exception('TypeError: Failed to fetch')), UploadErrorKind.retry);
    });
    test('quá thời gian chờ', () {
      expect(classifyUploadError(TimeoutException('chậm')), UploadErrorKind.retry);
    });
    test('không làm mới được phiên đăng nhập khi offline', () {
      expect(classifyUploadError(AuthRetryableFetchException()), UploadErrorKind.retry);
    });
  });

  group('bị từ chối (ghi sync_rejections rồi đi tiếp – không được kẹt)', () {
    for (final code in ['400', '403', '404', '409', '413', '422']) {
      test('HTTP $code (kể cả 400 không có mã Postgres)', () {
        expect(classifyUploadError(pg(code)), UploadErrorKind.rejected);
      });
    }
    for (final code in ['PGRST100', 'PGRST102', 'PGRST116', 'PGRST200', 'PGRST204', 'PGRST205']) {
      test('PostgREST $code (yêu cầu sai / thiếu cột hay bảng)', () {
        expect(classifyUploadError(pg(code)), UploadErrorKind.rejected);
      });
    }
    for (final code in ['22P02', '23502', '23503', '23505', '23514', '42501', '42703', 'P0001', 'BK001', 'BK004']) {
      test('Postgres $code', () => expect(classifyUploadError(pg(code)), UploadErrorKind.rejected));
    }
    test('PostgrestException KHÔNG có mã → từ chối (trước đây bị thử lại mãi → kẹt)', () {
      expect(classifyUploadError(pg(null)), UploadErrorKind.rejected);
      expect(classifyUploadError(pg('')), UploadErrorKind.rejected);
    });
  });

  group('lỗi lạ', () {
    test('lỗi trong app (ví dụ sai kiểu dữ liệu) → unknown', () {
      expect(classifyUploadError(StateError('lạ')), UploadErrorKind.unknown);
      expect(classifyUploadError(const FormatException('lạ')), UploadErrorKind.unknown);
    });
  });

  test('mã + lời nhắn lỗi để ghi sync_rejections', () {
    final e = PostgrestException(message: 'new row violates row-level security', code: '42501', details: 'x');
    expect(uploadErrorCode(e), '42501');
    expect(uploadErrorMessage(e), 'new row violates row-level security – x');
    expect(uploadErrorCode(pg(null)), 'HTTP');
    expect(uploadErrorCode(StateError('a')), 'APP_ERROR');
  });

  group('RepeatedFailureGuard – cùng 1 lỗi quá 5 lần liên tiếp thì bỏ cuộc', () {
    test('5 lần liên tiếp cùng thay đổi + cùng lỗi → bỏ cuộc ở lần thứ 5', () {
      final guard = RepeatedFailureGuard();
      final results = [for (var i = 0; i < 5; i++) guard.recordFailure('op1', 'lỗi A')];
      expect(results, [false, false, false, false, true]);
    });

    test('lỗi khác hoặc thay đổi khác → đếm lại từ đầu', () {
      final guard = RepeatedFailureGuard();
      for (var i = 0; i < 4; i++) {
        guard.recordFailure('op1', 'lỗi A');
      }
      expect(guard.recordFailure('op1', 'lỗi B'), isFalse);
      expect(guard.count, 1);
      for (var i = 0; i < 3; i++) {
        guard.recordFailure('op1', 'lỗi B');
      }
      expect(guard.recordFailure('op2', 'lỗi B'), isFalse);
      expect(guard.count, 1);
    });

    test('gửi được (reset) → đếm lại từ đầu', () {
      final guard = RepeatedFailureGuard(maxSameFailures: 3);
      guard.recordFailure('op1', 'lỗi A');
      guard.recordFailure('op1', 'lỗi A');
      guard.reset();
      expect(guard.recordFailure('op1', 'lỗi A'), isFalse);
      expect(guard.recordFailure('op1', 'lỗi A'), isFalse);
      expect(guard.recordFailure('op1', 'lỗi A'), isTrue);
    });
  });
}
