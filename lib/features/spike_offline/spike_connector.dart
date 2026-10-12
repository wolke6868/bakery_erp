import 'package:flutter/foundation.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';

/// Mã lỗi Postgres không thể sửa bằng cách thử lại (sai dữ liệu, vi phạm ràng buộc, RLS).
final List<RegExp> _fatalResponseCodes = [
  RegExp(r'^22...$'),
  RegExp(r'^23...$'),
  RegExp(r'^42501$'),
];

/// Nối PowerSync với Supabase: lấy token đăng nhập và đẩy thay đổi cục bộ lên server.
class SpikeSupabaseConnector extends PowerSyncBackendConnector {
  Future<void>? _refreshFuture;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    await _refreshFuture;

    final session = Supabase.instance.client.auth.currentSession;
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
    _refreshFuture = Supabase.instance.client.auth
        .refreshSession()
        .timeout(const Duration(seconds: 5))
        .then((_) => null, onError: (_) => null);
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    final rest = Supabase.instance.client.rest;
    CrudEntry? lastOp;
    try {
      for (final op in transaction.crud) {
        lastOp = op;
        final table = rest.from(op.table);
        switch (op.op) {
          case UpdateType.put:
            final data = Map<String, dynamic>.of(op.opData!);
            data['id'] = op.id;
            await table.upsert(data);
          case UpdateType.patch:
            await table.update(op.opData!).eq('id', op.id);
          case UpdateType.delete:
            await table.delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } on PostgrestException catch (e) {
      if (e.code != null && _fatalResponseCodes.any((re) => re.hasMatch(e.code!))) {
        // Lỗi không thể thử lại: bỏ qua để không chặn hàng đợi.
        debugPrint('Upload lỗi, bỏ qua $lastOp: $e');
        await transaction.complete();
      } else {
        // Lỗi mạng/tạm thời: ném lại để PowerSync tự thử lại sau.
        rethrow;
      }
    }
  }
}
