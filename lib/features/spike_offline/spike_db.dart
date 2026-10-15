import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'spike_connector.dart';
import 'spike_schema.dart';

/// Database cục bộ dùng chung cho bản thử.
late final PowerSyncDatabase spikeDb;

/// Mở PowerSync và tự kết nối/ngắt theo trạng thái đăng nhập.
/// Gọi SAU khi đã khởi tạo Supabase (initSupabase).
Future<void> openSpikeDatabase() async {
  // Trên web, path chỉ là tên database lưu trong trình duyệt.
  spikeDb = PowerSyncDatabase(schema: spikeSchema, path: 'spike_offline.db');
  await spikeDb.initialize();

  final auth = Supabase.instance.client.auth;
  SpikeSupabaseConnector? connector;

  if (auth.currentSession != null) {
    connector = SpikeSupabaseConnector();
    spikeDb.connect(connector: connector);
  }

  auth.onAuthStateChange.listen(
    (data) async {
      switch (data.event) {
        case AuthChangeEvent.signedIn:
          connector = SpikeSupabaseConnector();
          spikeDb.connect(connector: connector!);
        case AuthChangeEvent.signedOut:
          connector = null;
          await spikeDb.disconnect();
        case AuthChangeEvent.tokenRefreshed:
          connector?.prefetchCredentials();
        default:
          break;
      }
    },
    // Lỗi làm mới token khi mất mạng: bỏ qua, thư viện tự thử lại.
    onError: (_) {},
  );
}

/// Số thay đổi trên máy chưa gửi được lên server.
Future<int> spikePendingChanges() async =>
    (await spikeDb.getUploadQueueStats()).count;

/// Đăng xuất và xóa dữ liệu cục bộ của người dùng này.
Future<void> spikeLogout() async {
  await spikeDb.disconnectAndClear();
  try {
    await Supabase.instance.client.auth.signOut();
  } catch (_) {
    // Mất mạng: phiên trên máy đã bị xóa trước khi gọi server, vẫn coi là đã đăng xuất.
  }
}
