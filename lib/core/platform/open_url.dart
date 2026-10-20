import 'open_url_stub.dart' if (dart.library.js_interop) 'open_url_web.dart';

/// Gọi điện (tel:...) hoặc mở trang web / Zalo (https://...).
/// Dùng sẵn trình duyệt, không cần cài thêm package.
void openUrl(String url) => openUrlNative(url);

/// Mở màn gọi điện của điện thoại.
void callPhone(String phone) => openUrl('tel:$phone');

/// Mở trò chuyện Zalo với số điện thoại.
void openZalo(String phone) => openUrl('https://zalo.me/$phone');
