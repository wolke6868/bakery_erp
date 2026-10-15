import 'package:flutter/material.dart';

import '../../../core/widgets/coming_soon.dart';

/// Tab Đợt bánh (làm ở Giai đoạn 4).
class BatchesTab extends StatelessWidget {
  const BatchesTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoon(
      icon: Icons.bakery_dining,
      title: 'Đợt bánh',
      description: 'Sắp có: gom đơn vào đợt, lượt nấu và giao bánh.',
    );
  }
}
