import 'package:flutter/material.dart';

import '../../../core/data/app_database.dart';

/// Đếm số người đang chờ duyệt vào cửa hàng (tự cập nhật theo dữ liệu đồng bộ).
class PendingMembersCount extends StatelessWidget {
  const PendingMembersCount({super.key, required this.storeId, required this.builder});

  final String storeId;
  final Widget Function(BuildContext context, int count) builder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: appDb.watch(
        "SELECT count(*) AS n FROM store_members WHERE store_id = ? AND status = 'pending'",
        parameters: [storeId],
      ),
      builder: (context, snapshot) =>
          builder(context, (snapshot.data?.firstOrNull?['n'] as int?) ?? 0),
    );
  }
}
