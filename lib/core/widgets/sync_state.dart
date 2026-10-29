import 'dart:async';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;

import '../data/app_database.dart';
import '../data/sync_health.dart';
import '../platform/network_status.dart';

/// Cách hiển thị một trạng thái đồng bộ.
class SyncView {
  const SyncView(this.icon, this.text, this.color, {this.isServerProblem = false});
  final IconData icon;
  final String text;
  final Color color;

  /// Máy có mạng nhưng không tới được máy chủ đồng bộ quá 10 phút.
  final bool isServerProblem;
}

String _timeText(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.hour)}:${two(l.minute)} ${two(l.day)}/${two(l.month)}';
}

/// Đã đồng bộ / Mất kết nối / Đang gửi X thay đổi / Đang kết nối /
/// Không kết nối được máy chủ đồng bộ (máy vẫn có mạng, quá 10 phút).
SyncView describeSync({
  required bool connected,
  required bool connecting,
  required int pending,
  DateTime? serverProblemSince,
}) {
  if (serverProblemSince != null) {
    final waiting = pending > 0 ? ' Có $pending thay đổi đang chờ gửi (không mất).' : '';
    return SyncView(
      Icons.cloud_off,
      'Không kết nối được máy chủ đồng bộ từ ${_timeText(serverProblemSince)} – dữ liệu mới từ '
      'máy khác sẽ không hiện. Hãy báo người quản lý.$waiting',
      Colors.deepOrange.shade700,
      isServerProblem: true,
    );
  }
  if (!connected) {
    if (connecting && pending == 0) {
      return const SyncView(Icons.sync, 'Đang kết nối…', Colors.blueGrey);
    }
    return SyncView(
      Icons.cloud_off,
      pending > 0 ? 'Mất kết nối – $pending thay đổi chờ gửi' : 'Mất kết nối',
      Colors.red.shade700,
    );
  }
  if (pending > 0) {
    return SyncView(Icons.cloud_upload, 'Đang gửi $pending thay đổi…', Colors.blue.shade700);
  }
  return SyncView(Icons.cloud_done, 'Đã đồng bộ', Colors.green.shade700);
}

/// Dựng giao diện theo trạng thái đồng bộ + số thay đổi chờ gửi (tự cập nhật mỗi giây).
class SyncStateBuilder extends StatefulWidget {
  const SyncStateBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, SyncStatus status, int pending, SyncView view) builder;

  @override
  State<SyncStateBuilder> createState() => _SyncStateBuilderState();
}

class _SyncStateBuilderState extends State<SyncStateBuilder> {
  int _pending = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Mỗi giây: đếm thay đổi chờ gửi + dựng lại (để mốc 10 phút được kiểm tra đều).
  Future<void> _tick() async {
    final count = await pendingChangesCount();
    if (mounted) setState(() => _pending = count);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatus>(
      stream: appDb.statusStream,
      initialData: appDb.currentStatus,
      builder: (context, snapshot) {
        final status = snapshot.data!;
        final since = serverProblemSince(
          connected: status.connected,
          deviceOnline: isDeviceOnline(),
          disconnectedSince: SyncHealth.instance.disconnectedSince,
          lastSyncedAt: status.lastSyncedAt,
          now: DateTime.now(),
        );
        return widget.builder(context, status, _pending, describeSync(
            connected: status.connected,
            connecting: status.connecting,
            pending: _pending,
            serverProblemSince: since,
          ));
      },
    );
  }
}
