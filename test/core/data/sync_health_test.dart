// Test GIỮ LẠI: phân biệt "máy mất mạng" với "máy có mạng nhưng không tới được máy chủ
// đồng bộ quá 10 phút" (lib/core/data/sync_health.dart).
import 'package:bakery_erp/core/data/sync_health.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bakery_erp/core/widgets/sync_state.dart';

void main() {
  final now = DateTime(2026, 10, 25, 18, 30);
  final lastSync = DateTime(2026, 10, 25, 17, 54);

  DateTime? check({bool connected = false, bool online = true, Duration? disconnectedAgo, DateTime? last}) =>
      serverProblemSince(
        connected: connected,
        deviceOnline: online,
        disconnectedSince: disconnectedAgo == null ? null : now.subtract(disconnectedAgo),
        lastSyncedAt: last,
        now: now,
      );

  test('có mạng + không kết nối được quá 10 phút → báo sự cố, từ lần đồng bộ cuối', () {
    expect(check(disconnectedAgo: const Duration(minutes: 11), last: lastSync), lastSync);
  });

  test('chưa đủ 10 phút → chưa báo', () {
    expect(check(disconnectedAgo: const Duration(minutes: 9), last: lastSync), isNull);
  });

  test('máy MẤT MẠNG thật → không báo sự cố máy chủ (để hiện "Mất kết nối" bình thường)', () {
    expect(check(online: false, disconnectedAgo: const Duration(hours: 2), last: lastSync), isNull);
  });

  test('đang kết nối được → không báo', () {
    expect(check(connected: true, disconnectedAgo: const Duration(hours: 2)), isNull);
  });

  test('chưa từng đồng bộ → mốc là lúc app thấy mất kết nối', () {
    expect(check(disconnectedAgo: const Duration(minutes: 30)), now.subtract(const Duration(minutes: 30)));
  });

  test('SyncHealth ghi nhớ lúc mất kết nối, kết nối lại thì xóa', () {
    final health = SyncHealth.instance;
    health.observe(connected: true);
    expect(health.disconnectedSince, isNull);
    health.observe(connected: false, now: DateTime(2026, 1, 1, 8));
    health.observe(connected: false, now: DateTime(2026, 1, 1, 9)); // giữ mốc đầu tiên
    expect(health.disconnectedSince, DateTime(2026, 1, 1, 8));
    health.observe(connected: true);
    expect(health.disconnectedSince, isNull);
  });

  test('câu thông báo sự cố máy chủ', () {
    final view = describeSync(
      connected: false,
      connecting: false,
      pending: 3,
      serverProblemSince: DateTime(2026, 10, 25, 17, 54),
    );
    expect(view.isServerProblem, isTrue);
    expect(view.text, startsWith('Không kết nối được máy chủ đồng bộ từ 17:54 25/10 – dữ liệu mới từ máy khác'));
    expect(view.text, contains('Hãy báo người quản lý.'));
    expect(view.color, isNot(Colors.red.shade700));
    // Không có sự cố → giữ câu cũ.
    expect(describeSync(connected: false, connecting: false, pending: 0).text, 'Mất kết nối');
  });
}
