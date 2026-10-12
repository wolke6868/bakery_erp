// Server đơn giản để chạy thử bản build web trên máy (không cần cài thêm gì).
//
// Cách chạy (ở thư mục gốc dự án):  dart run tool/serve_web.dart
// Mở trình duyệt:                   http://localhost:8080
// Dừng server:                      bấm Ctrl + C
import 'dart:io';

const _root = 'build/web';
const _port = 8080;

const _contentTypes = {
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript; charset=utf-8',
  'mjs': 'text/javascript; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'wasm': 'application/wasm',
  'png': 'image/png',
  'ico': 'image/x-icon',
  'svg': 'image/svg+xml',
  'ttf': 'font/ttf',
  'otf': 'font/otf',
  'txt': 'text/plain; charset=utf-8',
};

Future<void> main() async {
  if (!File('$_root/index.html').existsSync()) {
    stderr.writeln('Chưa có bản build. Hãy chạy trước: dart run tool/build_web.dart');
    exit(1);
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
  stdout.writeln('Đang chạy tại http://localhost:$_port  (bấm Ctrl + C để dừng)');

  await for (final request in server) {
    var path = Uri.decodeComponent(request.uri.path);
    if (path.endsWith('/')) path = '${path}index.html';
    var file = File('$_root$path');
    if (path.contains('..') || !file.existsSync()) {
      // Thiếu file thật (có đuôi .js, .png...) thì báo 404.
      if (path.split('/').last.contains('.')) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      // Đường dẫn của trang trong app thì trả về index.html cho app tự xử lý.
      file = File('$_root/index.html');
    }
    final ext = file.path.split('.').last.toLowerCase();
    request.response.headers
      ..set(HttpHeaders.contentTypeHeader, _contentTypes[ext] ?? 'application/octet-stream')
      ..set(HttpHeaders.cacheControlHeader, 'no-cache');
    await request.response.addStream(file.openRead());
    await request.response.close();
  }
}
