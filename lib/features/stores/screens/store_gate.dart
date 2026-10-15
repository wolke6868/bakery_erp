import 'package:flutter/material.dart';

import '../../auth/data/auth_repository.dart';
import '../data/store_session.dart';
import 'pending_screen.dart';
import 'start_screen.dart';
import 'store_chooser_screen.dart';

/// Màn đầu tiên sau khi đăng nhập: tự chọn màn theo cửa hàng của người dùng,
/// và tự đổi màn khi dữ liệu đồng bộ thay đổi (ví dụ vừa được duyệt, bị cho nghỉ).
/// Đã có cửa hàng đang làm việc → điều hướng tự chuyển sang khung 4 tab.
class StoreGate extends StatelessWidget {
  const StoreGate({super.key, required this.auth, required this.session});

  final AuthRepository auth;
  final StoreSession session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.stage) {
        // ready: chỉ hiện chớp nhoáng trước khi điều hướng chuyển sang /orders.
        StoreStage.loading || StoreStage.ready => const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Đang tải dữ liệu cửa hàng…'),
                ],
              ),
            ),
          ),
        StoreStage.start => StartScreen(auth: auth, session: session),
        StoreStage.pending => PendingScreen(auth: auth, session: session),
        StoreStage.choose => StoreChooserScreen(auth: auth, session: session),
      },
    );
  }
}
