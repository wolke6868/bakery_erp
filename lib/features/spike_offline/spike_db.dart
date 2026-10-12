import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import 'spike_connector.dart';
import 'spike_schema.dart';

/// Database cục bộ dùng chung cho bản thử.
late final PowerSyncDatabase spikeDb;

/// Khởi tạo Supabase + PowerSync và tự kết nối/ngắt theo trạng thái đăng nhập.
Future<void> openSpikeDatabase() async {
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );

  // Trên web, path chỉ là tên database lưu trong trình duyệt.
  spikeDb = PowerSyncDatabase(schema: spikeSchema, path: 'spike_offline.db');
  await spikeDb.initialize();

  final auth = Supabase.instance.client.auth;
  SpikeSupabaseConnector? connector;

  if (auth.currentSession != null) {
    connector = SpikeSupabaseConnector();
    spikeDb.connect(connector: connector);
  }

  auth.onAuthStateChange.listen((data) async {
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
  });
}

bool get spikeConfigured =>
    AppConfig.supabaseUrl.isNotEmpty &&
    AppConfig.supabasePublishableKey.isNotEmpty &&
    AppConfig.powersyncUrl.isNotEmpty;

/// Đăng xuất và xóa dữ liệu cục bộ của người dùng này.
Future<void> spikeLogout() async {
  try {
    await Supabase.instance.client.auth.signOut();
  } catch (_) {
    // Mất mạng vẫn cho đăng xuất trên máy.
  }
  await spikeDb.disconnectAndClear();
}
