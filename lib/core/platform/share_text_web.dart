import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('navigator')
external JSObject get _navigator;

/// Gọi Web Share API (navigator.share): mở menu chia sẻ của điện thoại.
/// Trả về false nếu trình duyệt không hỗ trợ, để nơi gọi sao chép thay thế.
Future<bool> shareTextNative(String text) async {
  if (!_navigator.has('share')) return false;
  final data = JSObject()..['text'] = text.toJS;
  try {
    await _navigator.callMethod<JSPromise<JSAny?>>('share'.toJS, data).toDart;
    return true;
  } catch (e) {
    // Người dùng tự đóng menu chia sẻ (AbortError): coi như xong, không sao chép.
    if (e.toString().contains('AbortError')) return true;
    return false;
  }
}
