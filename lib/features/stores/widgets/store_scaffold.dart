import 'package:flutter/material.dart';

import '../../../core/widgets/sync_rejections.dart';
import '../../../core/widgets/sync_status_bar.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/widgets/logout_button.dart';
import '../data/store_session.dart';

/// Khung chung cho các màn cửa hàng: tiêu đề + nút Đăng xuất, thanh đồng bộ,
/// cảnh báo thay đổi bị từ chối, thông báo một lần (ví dụ bị cho nghỉ),
/// nội dung giữa màn rộng tối đa 480px.
class StoreScaffold extends StatelessWidget {
  const StoreScaffold({
    super.key,
    required this.title,
    required this.auth,
    required this.session,
    required this.children,
  });

  final String title;
  final AuthRepository auth;
  final StoreSession session;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final notice = session.notice;
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: [LogoutIconButton(auth: auth)]),
      body: SafeArea(
        child: Column(
          children: [
            const SyncStatusBar(),
            const SyncRejectionBanner(),
            if (notice != null)
              MaterialBanner(
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                leading: const Icon(Icons.info_outline),
                content: Text(notice),
                actions: [TextButton(onPressed: session.clearNotice, child: const Text('Đóng'))],
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút lớn rộng hết khung (theo quy ước giao diện: tự bọc SizedBox).
class WideButton extends StatelessWidget {
  const WideButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.outlined = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = outlined
        ? OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label))
        : FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));
    return SizedBox(width: double.infinity, child: child);
  }
}

/// Khung báo lỗi đỏ nhạt.
class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(color: colors.onErrorContainer))),
        ],
      ),
    );
  }
}
