import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/sync_rejections.dart';
import '../../../core/widgets/sync_status_bar.dart';
import '../data/auth_repository.dart';
import '../widgets/debug_info_panel.dart';

/// Màn TẠM sau khi đăng nhập. Màn chính thật làm ở bước sau.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _busy = false;

  Future<void> _logout() async {
    setState(() => _busy = true);
    try {
      final pending = await widget.auth.pendingChanges();
      if (pending > 0) {
        if (!mounted) return;
        final confirmed = await _confirmLoseChanges(pending);
        if (confirmed != true) return;
      }
      await widget.auth.signOutAndClear();
      // Đăng xuất xong, điều hướng tự về màn Đăng nhập.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Mặc định là "Ở lại" (không đăng xuất).
  Future<bool?> _confirmLoseChanges(int pending) {
    final colors = Theme.of(context).colorScheme;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: colors.error, size: 40),
        title: Text('Còn $pending thay đổi chưa gửi'),
        content: Text(
          'Còn $pending thay đổi chưa gửi lên server, đăng xuất sẽ mất các thay đổi này.\n\n'
          'Hãy kết nối mạng và đợi gửi xong rồi mới đăng xuất.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vẫn đăng xuất'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Ở lại'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bakery ERP')),
      body: SafeArea(
        child: Column(
          children: [
            const SyncStatusBar(),
            const SyncRejectionBanner(),
            Expanded(child: _buildContent(theme)),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.bakery_dining, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'Xin chào ${widget.auth.displayName}',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(widget.auth.email, textAlign: TextAlign.center),
              const SizedBox(height: 32),
              // TẠM: lối vào bản thử ghi chú để test offline (xóa ở bước 1.7).
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => context.push('/spike'),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Bản thử ghi chú (tạm)'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _logout,
                  icon: const Icon(Icons.logout),
                  label: Text(_busy ? 'Đang đăng xuất…' : 'Đăng xuất'),
                ),
              ),
              const SizedBox(height: 24),
              // TẠM: xóa ở bước 1.7.
              const DebugInfoPanel(),
            ],
          ),
        ),
      ),
    );
  }
}
