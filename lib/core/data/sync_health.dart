// Theo dõi "máy có mạng nhưng KHÔNG tới được máy chủ đồng bộ" (ví dụ instance PowerSync
// bị tắt). Phân biệt với máy mất mạng thật. Có unit test: test/core/data/sync_health_test.dart.

/// Quá thời gian này mà vẫn không kết nối được (dù máy có mạng) → báo người dùng.
const serverProblemThreshold = Duration(minutes: 10);

/// Thời điểm bắt đầu có sự cố máy chủ đồng bộ, hoặc null nếu không có sự cố.
///
/// Có sự cố khi: máy CÓ mạng ([deviceOnline]) + không kết nối được ([connected] = false)
/// liên tục ít nhất [threshold] (tính từ [disconnectedSince] – lúc app thấy mất kết nối).
/// Thời điểm trả về = lần đồng bộ cuối ([lastSyncedAt]) nếu có, không thì [disconnectedSince].
DateTime? serverProblemSince({
  required bool connected,
  required bool deviceOnline,
  required DateTime? disconnectedSince,
  required DateTime? lastSyncedAt,
  required DateTime now,
  Duration threshold = serverProblemThreshold,
}) {
  if (connected || !deviceOnline || disconnectedSince == null) return null;
  if (now.difference(disconnectedSince) < threshold) return null;
  if (lastSyncedAt != null && lastSyncedAt.isBefore(disconnectedSince)) return lastSyncedAt;
  return disconnectedSince;
}

/// Ghi nhớ lúc app bắt đầu thấy mất kết nối máy chủ đồng bộ (dùng chung toàn app).
class SyncHealth {
  SyncHealth._();

  static final instance = SyncHealth._();

  DateTime? _disconnectedSince;

  DateTime? get disconnectedSince => _disconnectedSince;

  /// Gọi mỗi khi trạng thái đồng bộ đổi.
  void observe({required bool connected, DateTime? now}) {
    if (connected) {
      _disconnectedSince = null;
    } else {
      _disconnectedSince ??= now ?? DateTime.now();
    }
  }
}
