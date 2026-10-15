import 'package:flutter/material.dart';

import '../../../core/data/app_database.dart';
import '../../../core/widgets/sync_rejections.dart';
import '../../../core/widgets/sync_status_bar.dart';
import '../data/store_repository.dart';
import '../data/store_session.dart';
import '../widgets/store_code_card.dart';

/// Quản lý thành viên (chỉ chủ quán). Duyệt / Từ chối / Cho nghỉ ghi trên máy
/// và gửi lên qua PowerSync (chạy được khi offline; trigger trên server kiểm
/// soát bước đổi trạng thái hợp lệ).
class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key, required this.session});

  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final store = session.current;
        return Scaffold(
          appBar: AppBar(title: const Text('Thành viên')),
          body: SafeArea(
            child: Column(
              children: [
                const SyncStatusBar(),
                const SyncRejectionBanner(),
                Expanded(
                  child: store == null || !store.isOwner
                      ? const Center(child: Text('Chỉ chủ quán xem được màn này.'))
                      : _MembersList(storeId: store.storeId, storeName: store.storeName),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MembersList extends StatelessWidget {
  const _MembersList({required this.storeId, required this.storeName});

  final String storeId;
  final String storeName;

  static const _repo = StoreRepository();

  Future<void> _confirmRemove(BuildContext context, String memberId, String name) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cho $name nghỉ?'),
        content: Text(
          '$name sẽ mất quyền xem và sửa dữ liệu của "$storeName" ngay khi đồng bộ. '
          'Sau này họ có thể xin vào lại bằng mã cửa hàng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Không'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cho nghỉ'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _repo.setMemberStatus(memberId, 'removed');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: appDb.watch('SELECT code FROM stores WHERE id = ?', parameters: [storeId]),
      builder: (context, storeSnap) {
        final code = storeSnap.data?.firstOrNull?['code'] as String?;
        return StreamBuilder(
          stream: appDb.watch(
            'SELECT * FROM store_members WHERE store_id = ? ORDER BY created_at',
            parameters: [storeId],
          ),
          builder: (context, snapshot) {
            final rows = snapshot.data;
            if (rows == null) return const Center(child: CircularProgressIndicator());
            final pending = rows.where((r) => r['status'] == 'pending').toList();
            final approved = rows.where((r) => r['status'] == 'approved').toList();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (code != null) StoreCodeCard(storeName: storeName, code: code),
                const SizedBox(height: 24),
                Text('Chờ duyệt (${pending.length})', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (pending.isEmpty) const Text('Không có ai đang chờ duyệt.'),
                for (final r in pending)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _name(r),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _repo.setMemberStatus(r['id'] as String, 'rejected'),
                                  child: const Text('Từ chối'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () =>
                                      _repo.setMemberStatus(r['id'] as String, 'approved'),
                                  child: const Text('Duyệt'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                Text('Đã duyệt (${approved.length})', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final r in approved)
                  Card(
                    child: ListTile(
                      minTileHeight: 64,
                      leading: Icon(r['role'] == 'owner' ? Icons.star : Icons.person),
                      title: Text(_name(r)),
                      subtitle: Text(r['role'] == 'owner' ? 'Chủ quán' : 'Nhân viên'),
                      trailing: r['role'] == 'owner'
                          ? null
                          : TextButton(
                              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                              onPressed: () =>
                                  _confirmRemove(context, r['id'] as String, _name(r)),
                              child: const Text('Cho nghỉ'),
                            ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  String _name(Map<String, dynamic> row) {
    final name = (row['display_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? '(chưa có tên)' : name;
  }
}
