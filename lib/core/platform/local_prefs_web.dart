import 'dart:js_interop';

@JS('localStorage')
external _Storage get _localStorage;

extension type _Storage(JSObject _) implements JSObject {
  external JSString? getItem(JSString key);
  external void setItem(JSString key, JSString value);
}

String? readLocalPrefNative(String key) {
  try {
    return _localStorage.getItem('bakery_erp.$key'.toJS)?.toDart;
  } catch (_) {
    return null;
  }
}

void writeLocalPrefNative(String key, String value) {
  try {
    _localStorage.setItem('bakery_erp.$key'.toJS, value.toJS);
  } catch (_) {
    // Trình duyệt chặn lưu (chế độ riêng tư…) → bỏ qua, chỉ là lựa chọn hiển thị.
  }
}
