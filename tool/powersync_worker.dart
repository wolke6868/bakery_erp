// Điểm vào để TỰ BIÊN DỊCH worker database của PowerSync (web/powersync_db.worker.js)
// từ đúng các thư viện app đang dùng (pubspec.lock). tool/build_web.dart gọi file này.
//
// Vì sao không dùng file tải sẵn từ GitHub (dart run powersync:setup_web):
// file tải sẵn được đóng gói với phiên bản sqlite_async cũ hơn bản app dùng → app gửi
// lệnh worker không hiểu ("installBroadcastUpdates") → lỗi worker → kẹt đồng bộ.
import 'package:powersync/web_worker.dart' as powersync_worker;

void main() => powersync_worker.main();
