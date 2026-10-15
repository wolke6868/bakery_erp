import 'package:flutter/material.dart';

import 'sync_state.dart';

/// Thanh trạng thái đồng bộ gọn: Đã đồng bộ / Mất kết nối / Đang gửi X thay đổi.
class SyncStatusBar extends StatelessWidget {
  const SyncStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    return SyncStateBuilder(
      builder: (context, status, pending) {
        final view = describeSync(status, pending);
        return Container(
          width: double.infinity,
          color: view.color.withValues(alpha: 0.12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(view.icon, size: 18, color: view.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  view.text,
                  style: TextStyle(color: view.color, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
