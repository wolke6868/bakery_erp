import 'dart:async';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;

import '../data/app_database.dart';

/// Thanh trạng thái đồng bộ gọn: Đã đồng bộ / Mất kết nối / Đang gửi X thay đổi.
class SyncStatusBar extends StatefulWidget {
  const SyncStatusBar({super.key});

  @override
  State<SyncStatusBar> createState() => _SyncStatusBarState();
}

class _SyncStatusBarState extends State<SyncStatusBar> {
  int _pending = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshPending();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshPending());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshPending() async {
    final count = await pendingChangesCount();
    if (mounted && count != _pending) setState(() => _pending = count);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatus>(
      stream: appDb.statusStream,
      initialData: appDb.currentStatus,
      builder: (context, snapshot) {
        final status = snapshot.data!;
        final (icon, text, color) = switch (status) {
          SyncStatus(connected: false, connecting: true) when _pending == 0 => (
              Icons.sync,
              'Đang kết nối…',
              Colors.blueGrey,
            ),
          SyncStatus(connected: false) => (
              Icons.cloud_off,
              _pending > 0 ? 'Mất kết nối – $_pending thay đổi chờ gửi' : 'Mất kết nối',
              Colors.red.shade700,
            ),
          _ when _pending > 0 => (Icons.cloud_upload, 'Đang gửi $_pending thay đổi…', Colors.blue.shade700),
          _ => (Icons.cloud_done, 'Đã đồng bộ', Colors.green.shade700),
        };
        return Container(
          width: double.infinity,
          color: color.withValues(alpha: 0.12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        );
      },
    );
  }
}
