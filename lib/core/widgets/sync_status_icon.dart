import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;

import 'sync_state.dart';

/// Biểu tượng trạng thái đồng bộ nhỏ gọn cho thanh tiêu đề. Bấm vào xem chi tiết.
class SyncStatusIcon extends StatelessWidget {
  const SyncStatusIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return SyncStateBuilder(
      builder: (context, status, pending) {
        final view = describeSync(status, pending);
        return IconButton(
          tooltip: view.text,
          onPressed: () => _showDetails(context),
          icon: Badge(
            isLabelVisible: pending > 0,
            label: Text('$pending'),
            child: Icon(view.icon, color: view.color),
          ),
        );
      },
    );
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SyncStateBuilder(
          builder: (context, status, pending) => _SyncDetails(status: status, pending: pending),
        ),
      ),
    );
  }
}

class _SyncDetails extends StatelessWidget {
  const _SyncDetails({required this.status, required this.pending});

  final SyncStatus status;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final view = describeSync(status, pending);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(view.icon, color: view.color, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  view.text,
                  style: theme.textTheme.titleLarge?.copyWith(color: view.color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Thay đổi chờ gửi: $pending'),
          const SizedBox(height: 4),
          Text('Đồng bộ lần cuối: ${_formatTime(status.lastSyncedAt)}'),
          const SizedBox(height: 16),
          Text(
            status.connected
                ? 'Dữ liệu đang được đồng bộ với server.'
                : 'Bạn vẫn dùng app bình thường. Thay đổi được lưu trên máy và '
                    'tự gửi lên khi có mạng.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime? time) {
  final t = time?.toLocal();
  if (t == null) return 'chưa có';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}/${t.year}';
}
