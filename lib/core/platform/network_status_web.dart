import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('navigator')
external JSObject get _navigator;

/// navigator.onLine của trình duyệt.
bool isDeviceOnlineNative() {
  final value = _navigator.getProperty<JSAny?>('onLine'.toJS);
  return (value != null && value.isA<JSBoolean>()) ? (value as JSBoolean).toDart : true;
}
