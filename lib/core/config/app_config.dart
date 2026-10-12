/// Cấu hình kết nối. Chỉ chứa khóa CÔNG KHAI (publishable/anon), được phép commit.
/// KHÔNG BAO GIỜ dán service_role key hay mật khẩu vào đây.
class AppConfig {
  /// Ví dụ: https://xxxx.supabase.co
  static const String supabaseUrl = 'https://iubhcpltfgufjchabvnu.supabase.co';

  /// Supabase publishable key (sb_publishable_...) hoặc anon key.
  static const String supabasePublishableKey =
      'sb_publishable_0K7tPJGSE1HhnDfpl2iUVQ_PNUcq5iD';

  /// Ví dụ: https://xxxx.powersync.journeyapps.com
  static const String powersyncUrl =
      'https://6acce3502f27853eb0ae68fa.powersync.journeyapps.com';
}
