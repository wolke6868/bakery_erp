import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../data/sync_rejection_messages.dart';

/// Cảnh báo màu cam "Có X thay đổi không lưu được". Ẩn khi không có.
/// Bấm vào → xem danh sách chi tiết.
class SyncRejectionBanner extends StatelessWidget {
  const SyncRejectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: appDb.watch('SELECT count(*) AS n FROM sync_rejections'),
      builder: (context, snapshot) {
        final count = (snapshot.data?.first['n'] as int?) ?? 0;
        if (count == 0) return const SizedBox.shrink();
        return Material(
          color: Colors.orange.shade100,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SyncRejectionsScreen()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.orange.shade900),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Có $count thay đổi không lưu được',
                      style: TextStyle(
                        color: Colors.orange.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text('Xem', style: TextStyle(color: Colors.orange.shade900)),
                  Icon(Icons.chevron_right, color: Colors.orange.shade900),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Danh sách các thay đổi bị server từ chối, giải thích bằng tiếng Việt.
class SyncRejectionsScreen extends StatelessWidget {
  const SyncRejectionsScreen({super.key});

  Future<void> _acknowledge(BuildContext context) async {
    await appDb.execute('DELETE FROM sync_rejections');
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thay đổi không lưu được')),
      body: StreamBuilder(
        stream: appDb.watch('SELECT * FROM sync_rejections ORDER BY created_at DESC'),
        builder: (context, snapshot) {
          final rows = snapshot.data;
          if (rows == null) return const Center(child: CircularProgressIndicator());
          if (rows.isEmpty) {
            return const Center(child: Text('Không còn thay đổi nào bị từ chối.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              if (i == 0) {
                return const Text(
                  'Server không nhận các thay đổi dưới đây, nên chúng KHÔNG được lưu. '
                  'Dữ liệu trên máy sẽ tự trở về như trên server.',
                );
              }
              final row = rows[i - 1];
              final table = row['table_name'] as String? ?? '';
              final op = row['op'] as String? ?? '';
              final code = row['error_code'] as String? ?? '';
              final message = row['error_message'] as String? ?? '';
              final data = _decode(row['op_data'] as String?);
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rejectionTitle(table, op),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        explainRejection(
                          table: table,
                          op: op,
                          code: code,
                          message: message,
                          data: data,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mã lỗi $code · ${_formatTime(row['created_at'] as String?)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _acknowledge(context),
              child: const Text('Đã hiểu'),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatTime(String? iso) {
  final t = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}/${t.year}';
}

/// Dữ liệu đã gửi (JSON) → Map; lỗi định dạng thì bỏ qua.
Map<String, dynamic>? _decode(String? json) {
  if (json == null) return null;
  try {
    final value = jsonDecode(json);
    return value is Map<String, dynamic> ? value : null;
  } on FormatException {
    return null;
  }
}
