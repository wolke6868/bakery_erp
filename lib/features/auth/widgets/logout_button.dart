import 'package:flutter/material.dart';

import '../data/auth_repository.dart';

/// Đăng xuất có cảnh báo: nếu còn thay đổi chưa gửi → hỏi lại, mặc định "Ở lại".
Future<void> logoutWithWarning(BuildContext context, AuthRepository auth) async {
  final pending = await auth.pendingChanges();
  if (pending > 0) {
    if (!context.mounted) return;
    final confirmed = await _confirmLoseChanges(context, pending);
    if (confirmed != true) return;
  }
  await auth.signOutAndClear();
  // Đăng xuất xong, điều hướng tự về màn Đăng nhập.
}

Future<bool?> _confirmLoseChanges(BuildContext context, int pending) {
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

/// Nút Đăng xuất nhỏ cho thanh tiêu đề.
class LogoutIconButton extends StatefulWidget {
  const LogoutIconButton({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<LogoutIconButton> createState() => _LogoutIconButtonState();
}

class _LogoutIconButtonState extends State<LogoutIconButton> {
  bool _busy = false;

  Future<void> _logout() async {
    setState(() => _busy = true);
    try {
      await logoutWithWarning(context, widget.auth);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Đăng xuất',
      icon: const Icon(Icons.logout),
      onPressed: _busy ? null : _logout,
    );
  }
}
