import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/store_scaffold.dart';

/// Đã có cửa hàng, muốn tạo hoặc tham gia thêm cửa hàng khác.
class AddStoreScreen extends StatelessWidget {
  const AddStoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cửa hàng khác')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WideButton(
                    icon: Icons.add_business,
                    label: 'Tạo cửa hàng mới',
                    onPressed: () => context.pushReplacement('/stores/create'),
                  ),
                  const SizedBox(height: 12),
                  WideButton(
                    icon: Icons.group_add,
                    label: 'Tham gia bằng mã cửa hàng',
                    outlined: true,
                    onPressed: () => context.pushReplacement('/stores/join'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
