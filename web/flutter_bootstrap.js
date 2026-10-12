{{flutter_js}}
{{flutter_build_config}}

// Service worker tự viết: sw.js được tool/build_web.dart sinh ra khi build.
// Không dùng service worker cũ của Flutter (đã bị Flutter bỏ).
// Khi chạy `flutter run` không có sw.js nên việc đăng ký chỉ báo cảnh báo, không ảnh hưởng.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('sw.js').catch((e) => {
    console.warn('Không đăng ký được service worker:', e);
  });
}

_flutter.loader.load();
