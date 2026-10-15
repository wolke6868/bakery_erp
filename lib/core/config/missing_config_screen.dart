import 'package:flutter/material.dart';

/// Hiện khi chưa dán cấu hình vào lib/core/config/app_config.dart.
class MissingConfigScreen extends StatelessWidget {
  const MissingConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Chưa có cấu hình.\nHãy dán supabaseUrl, supabasePublishableKey, '
            'powersyncUrl vào lib/core/config/app_config.dart rồi chạy lại.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
