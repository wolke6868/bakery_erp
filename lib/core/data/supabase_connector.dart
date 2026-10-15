import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'app_schema.dart';

/// Nối PowerSync với Supabase: lấy token đăng nhập, gửi thay đổi trên máy lên server.
///
/// Phân loại lỗi khi gửi (CLAUDE.md 3.2):
/// - Lỗi mạng / server tạm lỗi (5xx, hết hạn token...): ném lại lỗi → PowerSync
///   giữ thay đổi trong hàng đợi và tự thử lại sau. Không mất dữ liệu.
/// - Server từ chối dữ liệu (RLS 42501, khóa ngoại 23503, CHECK 23514, trùng 23505,
///   trigger báo lỗi...): ghi vào bảng sync_rejections để báo người dùng, rồi cho
///   hàng đợi đi tiếp để không bị kẹt.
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
      } on PostgrestException catch (e) {
        if (!_isRejection(e)) rethrow; // tạm lỗi → thử lại cả giao dịch sau
        await _recordRejection(database, op, e.code ?? '', _describe(e));
      }
      // Lỗi khác (mất mạng...) không bắt ở đây → PowerSync tự thử lại sau.
    }

    await transaction.complete();
  }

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

  /// true = server từ chối dữ liệu (thử lại cũng vô ích).
  /// false = lỗi tạm thời (mạng, server bận, token hết hạn) → thử lại sau.
  bool _isRejection(PostgrestException e) {
    final code = e.code ?? '';

    // Máy chủ trả trang lỗi không phải JSON: code là mã HTTP (ví dụ "502").
    final http = int.tryParse(code);
    if (code.length == 3 && http != null) {
      return http >= 400 && http < 500 && http != 401 && http != 408 && http != 429;
    }

    // Lỗi của PostgREST: PGRST0xx = mất kết nối database, PGRST3xx = token → thử lại.
    if (code.startsWith('PGRST')) {
      return !(code.startsWith('PGRST0') || code.startsWith('PGRST3'));
    }

    // Mã lỗi Postgres (5 ký tự). Các nhóm tạm thời → thử lại:
    // 08 kết nối, 40 xung đột giao dịch, 53 thiếu tài nguyên, 57 timeout/bảo trì,
    // 58 lỗi hệ thống, XX lỗi nội bộ.
    const retryClasses = {'08', '40', '53', '57', '58', 'XX'};
    if (code.length >= 2 && retryClasses.contains(code.substring(0, 2))) return false;

    // Còn lại (22 dữ liệu sai, 23 vi phạm ràng buộc, 42501 RLS, P0001 trigger...) → từ chối.
    return code.isNotEmpty;
  }

  String _describe(PostgrestException e) {
    final parts = [e.message, if (e.details != null && '${e.details}'.isNotEmpty) '${e.details}'];
    return parts.join(' – ');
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
