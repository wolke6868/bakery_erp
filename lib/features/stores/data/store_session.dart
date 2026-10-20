import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:powersync/powersync.dart' show SyncStatus;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_database.dart';
import '../models/membership.dart';

/// Màn hình cần hiện, tùy theo cửa hàng của người dùng.
enum StoreStage {
  /// Chưa đồng bộ lần đầu xong.
  loading,

  /// Chưa có cửa hàng đã duyệt, không có yêu cầu đang chờ.
  start,

  /// Chưa có cửa hàng đã duyệt, đang chờ chủ quán duyệt.
  pending,

  /// Có từ 2 cửa hàng đã duyệt, chưa chọn.
  choose,

  /// Đang làm việc ở một cửa hàng.
  ready,
}

/// Theo dõi các cửa hàng của người đang đăng nhập (dữ liệu đồng bộ qua PowerSync)
/// và cửa hàng đang làm việc (lưu trên máy, bảng local_kv).
class StoreSession extends ChangeNotifier {
  StoreSession(this._auth) {
    _synced = appDb.currentStatus.hasSynced == true;
    _statusSub = appDb.statusStream.listen(_onStatus);
    _authSub = _auth.onAuthStateChange.listen(
      (_) => _onUser(_auth.currentUser?.id),
      onError: (_) {},
    );
    _onUser(_auth.currentUser?.id);
  }

  static const _selectedKey = 'selected_store_id';

  final GoTrueClient _auth;
  late final StreamSubscription<SyncStatus> _statusSub;
  late final StreamSubscription<AuthState> _authSub;
  StreamSubscription<dynamic>? _membershipSub;
  StreamSubscription<dynamic>? _selectedSub;

  String? _userId;
  bool _synced = false;
  bool _membershipsLoaded = false;
  bool _selectionLoaded = false;
  List<Membership> _memberships = const [];
  String? _selectedStoreId;
  String? _notice;

  List<Membership> get memberships => _memberships;
  List<Membership> get approved => _memberships.where((m) => m.isApproved).toList();
  List<Membership> get pending => _memberships.where((m) => m.isPending).toList();
  List<Membership> get rejected => _memberships.where((m) => m.status == 'rejected').toList();
  List<Membership> get removed => _memberships.where((m) => m.status == 'removed').toList();

  /// Cửa hàng đang làm việc (null nếu chưa chọn).
  Membership? get current {
    for (final m in _memberships) {
      if (m.storeId == _selectedStoreId && m.isApproved) return m;
    }
    return null;
  }

  /// Thông báo một lần, ví dụ "Bạn không còn là thành viên của Tiệm X".
  String? get notice => _notice;

  void clearNotice() {
    if (_notice == null) return;
    _notice = null;
    notifyListeners();
  }

  StoreStage get stage {
    final ready = (_synced || _memberships.isNotEmpty) && _membershipsLoaded && _selectionLoaded;
    if (!ready) return StoreStage.loading;
    if (current != null) return StoreStage.ready;
    if (approved.length >= 2) return StoreStage.choose;
    if (approved.length == 1) return StoreStage.loading; // đang tự chọn
    if (pending.isNotEmpty) return StoreStage.pending;
    return StoreStage.start;
  }

  /// Chọn cửa hàng đang làm việc (null = bỏ chọn để chọn lại).
  Future<void> selectStore(String? storeId) async {
    await appDb.writeTransaction((tx) async {
      await tx.execute('DELETE FROM local_kv WHERE id = ?', [_selectedKey]);
      if (storeId != null) {
        await tx.execute('INSERT INTO local_kv (id, value) VALUES (?, ?)', [_selectedKey, storeId]);
      }
    });
  }

  void _onStatus(SyncStatus status) {
    final synced = status.hasSynced == true;
    if (synced != _synced) {
      _synced = synced;
      _update();
    }
  }

  void _onUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;
    _membershipSub?.cancel();
    _selectedSub?.cancel();
    _memberships = const [];
    _selectedStoreId = null;
    _notice = null;
    _membershipsLoaded = false;
    _selectionLoaded = false;
    if (userId != null) {
      _membershipSub = appDb
          .watch(
            'SELECT m.*, s.name AS current_store_name, s.code AS store_code '
            'FROM store_members m LEFT JOIN stores s ON s.id = m.store_id '
            'WHERE m.user_id = ? ORDER BY m.created_at',
            parameters: [userId],
            triggerOnTables: const ['store_members', 'stores'],
          )
          .listen((rows) {
            _memberships = rows.map(Membership.fromRow).toList();
            _membershipsLoaded = true;
            _update();
          });
      _selectedSub = appDb
          .watch('SELECT value FROM local_kv WHERE id = ?', parameters: [_selectedKey])
          .listen((rows) {
            _selectedStoreId = rows.isEmpty ? null : rows.first['value'] as String?;
            _selectionLoaded = true;
            _update();
          });
    }
    notifyListeners();
  }

  /// Kiểm tra cửa hàng đang chọn còn hợp lệ; tự chọn khi chỉ có 1 cửa hàng.
  void _update() {
    if (_membershipsLoaded && _selectionLoaded && (_synced || _memberships.isNotEmpty)) {
      final selected = _selectedStoreId;
      if (selected != null && current == null) {
        // Bị cho nghỉ / bị xóa khỏi cửa hàng đang chọn.
        final lost = _memberships.where((m) => m.storeId == selected).firstOrNull;
        if (lost != null) {
          _notice = 'Bạn không còn là thành viên của ${lost.storeName}.';
        }
        unawaited(selectStore(null));
      } else if (selected == null && approved.length == 1) {
        unawaited(selectStore(approved.first.storeId));
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _statusSub.cancel();
    _authSub.cancel();
    _membershipSub?.cancel();
    _selectedSub?.cancel();
    super.dispose();
  }
}
