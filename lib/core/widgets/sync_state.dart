import 'dart:async';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;

import '../data/app_database.dart';

/// Cách hiển thị một trạng thái đồng bộ.
class SyncView {
  const SyncView(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;
}

/// Đã đồng bộ / Mất kết nối / Đang gửi X thay đổi / Đang kết nối.
SyncView describeSync(SyncStatus status, int pending) {
  if (!status.connected) {
    if (status.connecting && pending == 0) {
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

/// Dựng giao diện theo trạng thái đồng bộ + số thay đổi chờ gửi (tự cập nhật).
class SyncStateBuilder extends StatefulWidget {
  const SyncStateBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, SyncStatus status, int pending) builder;

  @override
  State<SyncStateBuilder> createState() => _SyncStateBuilderState();
}

class _SyncStateBuilderState extends State<SyncStateBuilder> {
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
      builder: (context, snapshot) => widget.builder(context, snapshot.data!, _pending),
    );
  }
}
