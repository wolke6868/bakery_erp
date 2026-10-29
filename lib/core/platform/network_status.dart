import 'network_status_stub.dart' if (dart.library.js_interop) 'network_status_web.dart';

/// Trình duyệt / máy có đang có mạng không (navigator.onLine).
/// Lưu ý: true chỉ nghĩa là máy có kết nối mạng, KHÔNG chắc tới được máy chủ.
bool isDeviceOnline() => isDeviceOnlineNative();
