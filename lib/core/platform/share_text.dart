import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'share_text_stub.dart' if (dart.library.js_interop) 'share_text_web.dart';

/// Mở menu chia sẻ của máy (để gửi qua Zalo...). Máy/trình duyệt không hỗ trợ
/// chia sẻ thì tự sao chép nội dung để người dùng dán.
Future<void> shareOrCopy(BuildContext context, String text) async {
  if (await shareTextNative(text)) return;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã sao chép. Mở Zalo và dán để gửi.')),
    );
  }
}

/// Sao chép chữ và báo cho người dùng.
Future<void> copyText(BuildContext context, String text, {String? message}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message ?? 'Đã sao chép')),
    );
  }
}
