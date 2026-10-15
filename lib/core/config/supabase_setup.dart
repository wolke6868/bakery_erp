import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';

/// Đã dán đủ cấu hình vào app_config.dart chưa.
bool get isAppConfigured =>
    AppConfig.supabaseUrl.isNotEmpty &&
    AppConfig.supabasePublishableKey.isNotEmpty &&
    AppConfig.powersyncUrl.isNotEmpty;

/// Khởi tạo Supabase. Phiên đăng nhập đã lưu trên máy được lấy lại ngay,
/// kể cả khi mất mạng (thư viện chỉ xóa phiên khi server báo không hợp lệ).
Future<void> initSupabase() => Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
