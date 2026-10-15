import 'package:flutter/material.dart';

import '../data/store_session.dart';

/// Bảng chọn cửa hàng đang làm việc (hiện từ dưới lên).
Future<void> showStoreSwitcher(BuildContext context, StoreSession session) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Đổi cửa hàng', style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final m in session.approved)
            ListTile(
              minTileHeight: 64,
              leading: Icon(
                m.storeId == session.current?.storeId
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(m.storeName, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(m.isOwner ? 'Chủ quán' : 'Nhân viên'),
              onTap: () {
                Navigator.of(context).pop();
                session.selectStore(m.storeId);
              },
            ),
        ],
      ),
    ),
  );
}
