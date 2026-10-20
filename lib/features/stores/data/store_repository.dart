import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_database.dart';

/// Lỗi thao tác cửa hàng, đã đổi sang câu tiếng Việt.
class StoreFailure implements Exception {
  const StoreFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Kết quả gửi yêu cầu tham gia.
class JoinResult {
  const JoinResult({required this.storeId, required this.storeName, required this.status});
  final String storeId;
  final String storeName;
  final String status;
}

/// Thông tin cửa hàng vừa tạo (đã đồng bộ về máy).
class CreatedStore {
  const CreatedStore({required this.id, required this.name, required this.code});
  final String id;
  final String name;
  final String code;
}

/// Tạo / tham gia cửa hàng (gọi RPC, CẦN MẠNG) và quản lý thành viên (qua PowerSync, chạy được offline).
class StoreRepository {
  const StoreRepository();

  static const _rpcTimeout = Duration(seconds: 20);
  static const _syncTimeout = Duration(seconds: 30);

  SupabaseClient get _supabase => Supabase.instance.client;

  /// Gọi RPC create_store, rồi CHỜ cửa hàng + dòng thành viên đồng bộ về máy.
  Future<CreatedStore> createStore(String name) async {
    final String storeId;
    try {
      storeId = await _supabase
          .rpc<String>('create_store', params: {'p_name': name.trim()})
          .timeout(_rpcTimeout);
    } catch (e) {
      throw StoreFailure(_rpcError(e, network: 'Cần kết nối mạng để tạo cửa hàng.'));
    }

    try {
      final row = await appDb
          .watch(
            'SELECT s.id, s.name, s.code FROM store_members m '
            'JOIN stores s ON s.id = m.store_id '
            "WHERE m.store_id = ? AND m.user_id = ? AND m.status = 'approved'",
            parameters: [storeId, _userId],
            triggerOnTables: const ['store_members', 'stores'],
          )
          .firstWhere((rows) => rows.isNotEmpty)
          .timeout(_syncTimeout);
      final store = row.first;
      return CreatedStore(
        id: store['id'] as String,
        name: store['name'] as String? ?? name,
        code: store['code'] as String? ?? '',
      );
    } on TimeoutException {
      throw const StoreFailure(
        'Đã tạo cửa hàng nhưng chưa tải được về máy. Hãy kiểm tra mạng – '
        'cửa hàng sẽ tự hiện khi đồng bộ xong.',
      );
    }
  }

  /// Gọi RPC request_join_store. Đã là thành viên rồi thì báo lỗi.
  /// Gửi được thì CHỜ dòng "đang chờ duyệt" đồng bộ về máy (tối đa 30 giây).
  Future<JoinResult> requestJoin(String code) async {
    final Map<String, dynamic> data;
    try {
      data = await _supabase
          .rpc<Map<String, dynamic>>('request_join_store', params: {'p_code': code})
          .timeout(_rpcTimeout);
    } catch (e) {
      throw StoreFailure(_rpcError(e, network: 'Cần kết nối mạng để tham gia cửa hàng.'));
    }

    final result = JoinResult(
      storeId: data['store_id'] as String,
      storeName: data['store_name'] as String? ?? '',
      status: data['status'] as String? ?? 'pending',
    );
    if (result.status == 'approved') {
      throw StoreFailure('Bạn đã là thành viên của cửa hàng "${result.storeName}" rồi.');
    }

    try {
      await appDb
          .watch(
            "SELECT id FROM store_members WHERE store_id = ? AND user_id = ? AND status = 'pending'",
            parameters: [result.storeId, _userId],
          )
          .firstWhere((rows) => rows.isNotEmpty)
          .timeout(_syncTimeout);
    } on TimeoutException {
      // Yêu cầu đã gửi thành công trên server; màn hình sẽ tự cập nhật khi đồng bộ xong.
    }
    return result;
  }

  /// Duyệt / từ chối / cho nghỉ. Ghi trên máy, PowerSync gửi lên server
  /// (chạy được khi offline). Chỉ gửi cột status (server chỉ cho sửa cột này).
  Future<void> setMemberStatus(String memberId, String status) =>
      appDb.execute('UPDATE store_members SET status = ? WHERE id = ?', [status, memberId]);

  String get _userId => _supabase.auth.currentUser?.id ?? '';

  String _rpcError(Object e, {required String network}) {
    if (e is PostgrestException) {
      final message = e.message;
      if (message.contains('Không tìm thấy cửa hàng')) {
        return 'Mã cửa hàng không đúng. Hãy kiểm tra lại mã.';
      }
      if (message.contains('Tên cửa hàng không được để trống')) {
        return 'Hãy nhập tên cửa hàng.';
      }
      if (message.contains('Chưa đăng nhập') || (e.code ?? '').startsWith('PGRST3')) {
        return 'Phiên đăng nhập đã hết hạn. Hãy đăng xuất rồi đăng nhập lại.';
      }
      final status = int.tryParse(e.code ?? '');
      if ((status != null && status >= 500) || (e.code ?? '').startsWith('PGRST0')) {
        return 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau ít phút.';
      }
      return 'Có lỗi xảy ra: $message';
    }
    // Mất mạng, quá thời gian chờ, không làm mới được phiên khi offline...
    return network;
  }
}
