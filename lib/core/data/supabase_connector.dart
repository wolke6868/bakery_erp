import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'app_schema.dart';
import 'upload_errors.dart';

/// Nối PowerSync với Supabase: lấy token đăng nhập, gửi thay đổi trên máy lên server.
///
/// Phân loại lỗi khi gửi (CLAUDE.md 3.2, chi tiết: upload_errors.dart):
/// - Lỗi tạm thời (mạng, server 5xx, token hết hạn 401, quá tải 408/429): ném lại lỗi
///   → PowerSync giữ thay đổi trong hàng đợi và tự thử lại sau. Không mất dữ liệu.
/// - Server từ chối dữ liệu (mọi 4xx khác, mã PGRST…, RLS 42501, khóa ngoại 23503,
///   CHECK 23514, trùng 23505, trigger BK…, lỗi không có mã): ghi vào bảng
///   sync_rejections để báo người dùng, rồi cho hàng đợi đi tiếp.
/// - Lỗi lạ: thử lại, nhưng cùng 1 thay đổi gặp cùng 1 lỗi 5 lần liên tiếp thì ghi vào
///   sync_rejections và đi tiếp. KHÔNG BAO GIỜ để 1 thay đổi làm kẹt cả hàng đợi.
class SupabaseConnector extends PowerSyncBackendConnector {
  Future<void>? _refreshFuture;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    await _refreshFuture;

    final session = _supabase.auth.currentSession;
    if (session == null) return null;

    return PowerSyncCredentials(
      endpoint: AppConfig.powersyncUrl,
      token: session.accessToken,
      userId: session.user.id,
      expiresAt: session.expiresAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000),
    );
  }

  @override
  void invalidateCredentials() {
    // PowerSync báo token hỏng: thử làm mới phiên. Lỗi mạng thì bỏ qua (thử lại sau).
    _refreshFuture = _supabase.auth
        .refreshSession()
        .timeout(const Duration(seconds: 5))
        .then((_) => null, onError: (_) => null);
  }

  /// Gửi từng giao dịch (transaction) theo đúng thứ tự đã làm trên máy.
  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    for (final op in transaction.crud) {
      try {
        await _send(op);
      } on _RejectedByServer catch (e) {
        await _recordRejection(database, op, e.code, e.message);
      } catch (e) {
        switch (classifyUploadError(e)) {
          case UploadErrorKind.rejected:
            // Server từ chối dữ liệu → ghi lại cho người dùng xem, đi tiếp.
            await _recordRejection(database, op, uploadErrorCode(e), uploadErrorMessage(e));
          case UploadErrorKind.retry:
            // Lỗi tạm thời (mạng, 5xx, token) → giữ nguyên, PowerSync thử lại cả giao dịch sau.
            _guard.reset();
            rethrow;
          case UploadErrorKind.unknown:
            // Lỗi lạ: thử lại, nhưng cùng 1 thay đổi gặp cùng 1 lỗi quá N lần liên tiếp
            // thì coi là bị từ chối để không kẹt cả hàng đợi.
            final giveUp = _guard.recordFailure('${op.clientId}', e.toString());
            debugPrint('Gửi ${op.op.name} ${op.table}/${op.id} lỗi lạ '
                '(lần ${_guard.count}/${_guard.maxSameFailures}): $e');
            if (!giveUp) rethrow;
            await _recordRejection(
              database,
              op,
              uploadErrorCode(e),
              'Thử ${_guard.maxSameFailures} lần vẫn lỗi: ${uploadErrorMessage(e)}',
            );
        }
      }
    }

    _guard.reset();
    await transaction.complete();
  }

  /// Đếm lỗi lạ lặp lại của cùng 1 thay đổi (xem RepeatedFailureGuard).
  final _guard = RepeatedFailureGuard();

  Future<void> _send(CrudEntry op) async {
    final table = _supabase.from(op.table);
    switch (op.op) {
      case UpdateType.put:
        final data = _toServer(op.opData);
        data['id'] = op.id;
        await table.upsert(data);
      case UpdateType.patch:
        final rows = await table.update(_toServer(op.opData)).eq('id', op.id).select('id');
        // Sửa 0 dòng = dòng không còn trên server hoặc không có quyền (RLS lọc mất).
        if (rows.isEmpty) {
          throw const _RejectedByServer(
            'NO_ROWS',
            'Không có dòng nào được sửa (dòng đã bị xóa hoặc không có quyền).',
          );
        }
      case UpdateType.delete:
        await table.delete().eq('id', op.id);
    }
  }

  /// Đổi dữ liệu trên máy sang dạng server cần (0/1 → false/true).
  Map<String, dynamic> _toServer(Map<String, dynamic>? opData) {
    final data = Map<String, dynamic>.of(opData ?? const {});
    for (final column in booleanColumns) {
      final value = data[column];
      if (value is num) data[column] = value != 0;
    }
    return data;
  }

  Future<void> _recordRejection(
    PowerSyncDatabase database,
    CrudEntry op,
    String code,
    String message,
  ) async {
    debugPrint('Server từ chối ${op.op.name} ${op.table}/${op.id}: $code $message');
    await database.writeTransaction((tx) async {
      // Nếu giao dịch này đã được thử lại, thao tác này có thể đã được ghi rồi.
      final existing = await tx.getOptional(
        'SELECT id FROM sync_rejections WHERE crud_id = ?',
        [op.clientId],
      );
      if (existing != null) return;
      await tx.execute(
        'INSERT INTO sync_rejections '
        '(id, crud_id, table_name, op, row_id, op_data, error_code, error_message, created_at) '
        'VALUES (uuid(), ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          op.clientId,
          op.table,
          op.op.toJson(),
          op.id,
          op.opData == null ? null : jsonEncode(op.opData),
          code,
          message,
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
    });
  }
}

/// Server không báo lỗi nhưng thay đổi không được áp dụng (ví dụ sửa 0 dòng).
class _RejectedByServer implements Exception {
  const _RejectedByServer(this.code, this.message);
  final String code;
  final String message;
}
