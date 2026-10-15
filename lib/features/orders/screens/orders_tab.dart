import 'package:flutter/material.dart';

import '../../../core/widgets/coming_soon.dart';

/// Tab Đơn hàng (làm ở Giai đoạn 3).
class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoon(
      icon: Icons.receipt_long,
      title: 'Đơn hàng',
      description: 'Sắp có: tạo đơn, theo dõi trạng thái và thanh toán.',
    );
  }
}
