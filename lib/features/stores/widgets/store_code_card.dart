import 'package:flutter/material.dart';

import '../../../core/platform/share_text.dart';

/// Mã cửa hàng in to, rõ + nút Sao chép và Chia sẻ (gửi qua Zalo).
class StoreCodeCard extends StatelessWidget {
  const StoreCodeCard({super.key, required this.storeName, required this.code});

  final String storeName;
  final String code;

  String get _inviteText =>
      'Mời bạn tham gia cửa hàng "$storeName" trên Bakery ERP.\n'
      'Mã cửa hàng: $code\n'
      'Mở app → "Tham gia bằng mã cửa hàng" → nhập mã trên.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Mã cửa hàng', textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            SelectableText(
              code,
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 6,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Gửi mã này cho nhân viên để họ xin tham gia.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => copyText(context, code, message: 'Đã sao chép mã $code'),
                    icon: const Icon(Icons.copy),
                    label: const Text('Sao chép'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => shareOrCopy(context, _inviteText),
                    icon: const Icon(Icons.share),
                    label: const Text('Chia sẻ'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
