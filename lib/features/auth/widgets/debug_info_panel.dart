import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../core/data/app_database.dart';

/// TẠM (xóa ở bước 1.7): khung "Thông tin gỡ lỗi" để kiểm tra đồng bộ.
class DebugInfoPanel extends StatelessWidget {
  const DebugInfoPanel({super.key});

  /// Thêm 1 khách hàng vào cửa hàng KHÔNG tồn tại → server từ chối (RLS 42501).
  Future<void> _createRejectedChange(BuildContext context) async {
    await appDb.execute(
      'INSERT INTO customers (id, store_id, name, is_active, created_at, updated_at) '
      'VALUES (?, ?, ?, 1, ?, ?)',
      [
        const Uuid().v4(),
        const Uuid().v4(), // store_id ngẫu nhiên, không thuộc cửa hàng nào
        'Khách thử bị từ chối',
        DateTime.now().toUtc().toIso8601String(),
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã tạo 1 thay đổi. Khi có mạng, server sẽ từ chối.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Thông tin gỡ lỗi (tạm)', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            StreamBuilder(
              stream: appDb.watch('SELECT name, code FROM stores ORDER BY name'),
              builder: (context, snapshot) {
                final rows = snapshot.data;
                if (rows == null) return const Text('Đang đọc…');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Số cửa hàng đã đồng bộ về máy: ${rows.length}'),
                    for (final row in rows) Text('• ${row['name']} (mã ${row['code']})'),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _createRejectedChange(context),
                child: const Text('Thử tạo thay đổi bị từ chối'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
