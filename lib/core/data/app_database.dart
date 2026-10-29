import 'dart:async';

import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_schema.dart';
import 'sync_health.dart';
import 'supabase_connector.dart';

/// Database trên máy (PowerSync) dùng chung cho cả app.
late final PowerSyncDatabase appDb;

late final _SyncController _controller;

/// Mở database trên máy và tự kết nối / ngắt theo trạng thái đăng nhập.
/// Gọi SAU khi đã khởi tạo Supabase (initSupabase).
Future<void> openAppDatabase() async {
  // Trên web, path chỉ là tên database lưu trong trình duyệt.
  appDb = PowerSyncDatabase(schema: appSchema, path: 'bakery_erp.db');
  await appDb.initialize();
  // Ghi nhớ lúc mất kết nối máy chủ đồng bộ (để báo khi máy có mạng mà vẫn không kết nối được).
  SyncHealth.instance.observe(connected: appDb.currentStatus.connected);
  appDb.statusStream.listen((s) => SyncHealth.instance.observe(connected: s.connected));
  _controller = _SyncController(Supabase.instance.client.auth);
}

/// Số thay đổi trên máy chưa gửi được lên server.
Future<int> pendingChangesCount() async => (await appDb.getUploadQueueStats()).count;

/// Người dùng bấm Đăng xuất: ngắt đồng bộ, XÓA dữ liệu trên máy, rồi đăng xuất.
Future<void> signOutAndClearLocalData() => _controller.signOutAndClear();

/// Kết nối PowerSync theo phiên đăng nhập. Các sự kiện được xử lý lần lượt
/// (không chồng chéo).
class _SyncController {
  _SyncController(this._auth) {
    _enqueue(_auth.currentSession);
    _auth.onAuthStateChange.listen(
      (data) => _enqueue(data.session),
      // Lỗi làm mới token do mất mạng: KHÔNG ngắt, thư viện tự thử lại.
      onError: (_) {},
    );
  }

  static const _ownerKey = 'owner_user_id';

  final GoTrueClient _auth;
  SupabaseConnector? _connector;
  String? _connectedUserId;
  Future<void> _queue = Future.value();

  void _enqueue(Session? session) {
    _queue = _queue.then((_) => _apply(session)).catchError((_) {});
  }

  Future<void> _apply(Session? session) async {
    if (session == null) {
      // Server báo phiên hết hiệu lực: chỉ ngắt, GIỮ dữ liệu (có thể còn thay đổi chưa gửi).
      _connectedUserId = null;
      _connector = null;
      await appDb.disconnect();
      return;
    }

    final userId = session.user.id;
    if (_connectedUserId == userId) {
      // Cùng người dùng (ví dụ vừa làm mới token): chỉ báo PowerSync lấy token mới.
      _connector?.prefetchCredentials();
      return;
    }

    await _ensureDataBelongsTo(userId);
    _connectedUserId = userId;
    _connector = SupabaseConnector();
    unawaited(appDb.connect(connector: _connector!));
  }

  /// Dữ liệu trên máy của người khác (ví dụ người trước bị hết phiên, chưa bấm
  /// đăng xuất) thì xóa trước khi đồng bộ cho người mới.
  Future<void> _ensureDataBelongsTo(String userId) async {
    final row = await appDb.getOptional('SELECT value FROM local_kv WHERE id = ?', [_ownerKey]);
    final owner = row?['value'] as String?;
    if (owner != null && owner != userId) {
      await appDb.disconnectAndClear();
    }
    if (owner != userId) {
      await appDb.writeTransaction((tx) async {
        await tx.execute('DELETE FROM local_kv WHERE id = ?', [_ownerKey]);
        await tx.execute('INSERT INTO local_kv (id, value) VALUES (?, ?)', [_ownerKey, userId]);
      });
    }
  }

  Future<void> signOutAndClear() {
    final result = _queue.then((_) async {
      _connectedUserId = null;
      _connector = null;
      await appDb.disconnectAndClear(); // xóa cả bảng chỉ lưu trên máy
      try {
        await _auth.signOut();
      } catch (_) {
        // Mất mạng: phiên trên máy đã bị xóa trước khi gọi server, vẫn coi là đã đăng xuất.
      }
    });
    _queue = result.catchError((_) {});
    return result;
  }
}
