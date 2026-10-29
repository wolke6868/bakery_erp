// Build bản web release + sinh service worker (sw.js) để app mở lại được khi mất mạng.
//
// Cách chạy (ở thư mục gốc dự án):  dart run tool/build_web.dart
import 'dart:convert';
import 'dart:io';

const _buildDir = 'build/web';

/// Các file KHÔNG cần lưu sẵn: file debug, service worker, và các bộ renderer
/// chỉ dùng cho bản build WebAssembly (--wasm) mà app không dùng.
bool _shouldSkip(String path) =>
    path == 'sw.js' ||
    path == 'flutter_service_worker.js' ||
    path == '.last_build_id' ||
    path.endsWith('.symbols') ||
    path.endsWith('.map') ||
    path.startsWith('canvaskit/skwasm') ||
    path.startsWith('canvaskit/wimp') ||
    path.startsWith('canvaskit/webparagraph/');

Future<void> main() async {
  // Số phiên bản build: dùng cho cả service worker và dòng "Phiên bản" trong app.
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final version = '${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  final appVersion = _readPubspecVersion();

  stdout.writeln('1/3 Đang biên dịch worker database PowerSync từ thư viện trên máy...');
  await compilePowerSyncWorker();

  stdout.writeln('2/3 Đang build Flutter web (release, không dùng CDN của Google)...');
  final build = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
      // App đọc 2 giá trị này để hiện "Phiên bản" (lib/core/config/app_version.dart).
      '--dart-define=APP_VERSION=$appVersion',
      '--dart-define=APP_BUILD=$version',
    ],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await build.exitCode;
  if (code != 0) {
    stderr.writeln('Build thất bại (mã lỗi $code).');
    exit(code);
  }

  stdout.writeln('3/3 Đang sinh service worker...');
  final root = Directory(_buildDir);
  final assets = <String>[];
  var totalBytes = 0;
  await for (final entity in root.list(recursive: true)) {
    if (entity is! File) continue;
    final path = entity.path
        .substring(root.path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    if (_shouldSkip(path)) continue;
    assets.add(path);
    totalBytes += await entity.length();
  }
  assets.sort();

  final template = await File('tool/sw_template.js').readAsString();
  final sw = template
      .replaceFirst('__VERSION__', version)
      .replaceFirst('__ASSETS__', const JsonEncoder.withIndent('  ').convert(assets));
  await File('$_buildDir/sw.js').writeAsString(sw);

  final mb = (totalBytes / 1024 / 1024).toStringAsFixed(1);
  stdout.writeln('Xong! Phiên bản: $version — lưu sẵn ${assets.length} file ($mb MB).');
  stdout.writeln('Kết quả nằm trong thư mục $_buildDir');
}

/// Biên dịch web/powersync_db.worker.js từ ĐÚNG các thư viện app đang dùng (pubspec.lock),
/// thay cho file tải sẵn từ GitHub (có thể lệch phiên bản sqlite_async → lỗi worker
/// "No enum value with that name" → kẹt đồng bộ). Chỉ chép file .js vào web/.
Future<void> compilePowerSyncWorker() async {
  const tempDir = '.dart_tool/powersync_worker';
  await Directory(tempDir).create(recursive: true);
  final compile = await Process.start(
    'dart',
    ['compile', 'js', '-O4', '-o', '$tempDir/powersync_db.worker.js', 'tool/powersync_worker.dart'],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await compile.exitCode;
  if (code != 0) {
    stderr.writeln('Biên dịch worker PowerSync thất bại (mã lỗi $code).');
    exit(code);
  }
  await File('$tempDir/powersync_db.worker.js').copy('web/powersync_db.worker.js');
}

/// Đọc dòng "version: 1.0.0+1" trong pubspec.yaml.
String _readPubspecVersion() {
  final match = RegExp(r'^version:\s*(\S+)', multiLine: true)
      .firstMatch(File('pubspec.yaml').readAsStringSync());
  return match?.group(1) ?? '0.0.0';
}
