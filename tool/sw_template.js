'use strict';

// Service worker của Bakery ERP.
// File build/web/sw.js được tool/build_web.dart sinh ra từ mẫu này. Đừng sửa trực tiếp trong build/web.

const VERSION = '__VERSION__';
const CACHE_PREFIX = 'bakery-erp-';
const CACHE_NAME = CACHE_PREFIX + VERSION;

// Đường dẫn (tương đối so với sw.js) của mọi file cần lưu sẵn.
const ASSETS = __ASSETS__;

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE_NAME);
      // cache: 'reload' bỏ qua bộ nhớ HTTP của trình duyệt để chắc chắn lấy file mới.
      await cache.addAll(ASSETS.map((path) => new Request(path, { cache: 'reload' })));
      // Bản mới dùng được ngay, không chờ người dùng đóng hết tab.
      await self.skipWaiting();
    })()
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      // Xóa cache của các phiên bản cũ.
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((key) => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME)
          .map((key) => caches.delete(key))
      );
      await self.clients.claim();
    })()
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  // Chỉ xử lý file của chính app. Supabase, PowerSync và mọi tên miền khác đi thẳng ra mạng.
  if (new URL(request.url).origin !== self.location.origin) return;
  event.respondWith(respond(request));
});

async function respond(request) {
  const cache = await caches.open(CACHE_NAME);
  // Mở app (hoặc tải lại trang): luôn trả index.html đã lưu sẵn.
  const cached =
    request.mode === 'navigate'
      ? await cache.match('index.html')
      : await cache.match(request, { ignoreSearch: true });
  return cached || fetch(request);
}
