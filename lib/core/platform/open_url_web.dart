import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window')
external JSObject get _window;

/// tel: → mở trình gọi điện ngay trong trang; https: → mở tab/app mới
/// (trên điện thoại có cài Zalo, link zalo.me tự mở app Zalo).
void openUrlNative(String url) {
  if (url.startsWith('http')) {
    _window.callMethod<JSAny?>('open'.toJS, url.toJS, '_blank'.toJS);
  } else {
    _window.getProperty<JSObject>('location'.toJS)['href'] = url.toJS;
  }
}
