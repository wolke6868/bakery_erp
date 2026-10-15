/// Số phiên bản app. tool/build_web.dart truyền vào khi build
/// (--dart-define); chạy `flutter run` thì hiện "dev".
class AppVersion {
  AppVersion._();

  /// Lấy từ dòng "version:" trong pubspec.yaml, ví dụ 1.0.0+1.
  static const String version = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');

  /// Số build = số phiên bản service worker, ví dụ 20261015-111654.
  static const String build = String.fromEnvironment('APP_BUILD', defaultValue: 'dev');

  static String get label => version == 'dev' ? 'dev' : '$version (build $build)';
}
