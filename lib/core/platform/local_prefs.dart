import 'local_prefs_stub.dart' if (dart.library.js_interop) 'local_prefs_web.dart';

/// Lựa chọn hiển thị nhỏ lưu trên máy (localStorage của trình duyệt), ví dụ cách sắp xếp bảng.
/// KHÔNG dùng cho dữ liệu nghiệp vụ. Lỗi / không có localStorage → coi như chưa lưu.
String? readLocalPref(String key) => readLocalPrefNative(key);

void writeLocalPref(String key, String value) => writeLocalPrefNative(key, value);
