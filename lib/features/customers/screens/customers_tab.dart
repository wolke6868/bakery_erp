import 'package:flutter/material.dart';

import '../../../core/widgets/coming_soon.dart';

/// Tab Khách hàng (làm ở Giai đoạn 2).
class CustomersTab extends StatelessWidget {
  const CustomersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoon(
      icon: Icons.people_alt,
      title: 'Khách hàng',
      description: 'Sắp có: danh sách khách, số điện thoại và địa chỉ.',
    );
  }
}
