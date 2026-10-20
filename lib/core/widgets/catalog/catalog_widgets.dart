import 'package:flutter/material.dart';

/// Thông báo giữa màn khi danh sách trống / không tìm thấy.
class CatalogEmptyState extends StatelessWidget {
  const CatalogEmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Nhãn nhỏ "Đã ngừng".
class InactiveChip extends StatelessWidget {
  const InactiveChip({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('Đã ngừng', style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
    );
  }
}

/// Một dòng thông tin trong màn chi tiết: biểu tượng + nhãn + giá trị.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = (value == null || value!.trim().isEmpty) ? '—' : value!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                SelectableText(text, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiêu đề nhóm trong màn chi tiết.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Báo tên trùng (chặn lưu): "Đã có khách tên "…"" + nút mở dòng đó,
/// gợi ý "Dùng lại" nếu dòng đó đang ngừng, và gợi ý đặt tên phân biệt.
class DuplicateNameBox extends StatelessWidget {
  const DuplicateNameBox({
    super.key,
    required this.entityLabel,
    required this.name,
    required this.isActive,
    required this.example,
    required this.onOpen,
  });

  /// Ví dụ: "khách", "bánh", "nguyên liệu".
  final String entityLabel;

  /// Tên của dòng đang có sẵn.
  final String name;
  final bool isActive;

  /// Ví dụ tên phân biệt, như "Chị Lan – Q7".
  final String example;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textStyle = TextStyle(color: colors.onErrorContainer);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: colors.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Đã có $entityLabel tên "$name"${isActive ? '' : ' (đang ngừng dùng)'}.',
                  style: textStyle.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!isActive)
            Text(
              'Nếu đúng là $entityLabel cũ, hãy mở ra và bấm "Dùng lại" thay vì thêm mới.',
              style: textStyle,
            ),
          Text('Nếu là $entityLabel khác, hãy đặt tên phân biệt, ví dụ "$example".', style: textStyle),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.open_in_new),
            label: Text('Mở $entityLabel "$name"'),
          ),
        ],
      ),
    );
  }
}

/// Hộp xác nhận. [destructive] = nút xác nhận màu đỏ. Mặc định trả về false (không làm).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final colors = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Không')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: colors.error) : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Khung cuối màn chi tiết: Ngừng dùng / Dùng lại + Xóa.
/// Xóa chỉ hiện khi [usageCount] = 0; đang được dùng thì ẩn Xóa và gợi ý "Ngừng dùng"
/// (CLAUDE.md 3.2: chặn trước thao tác server chắc chắn từ chối).
class ActiveDeleteSection extends StatelessWidget {
  const ActiveDeleteSection({
    super.key,
    required this.isActive,
    required this.usageCount,
    required this.inUseHint,
    required this.onToggleActive,
    required this.onDelete,
  });

  final bool isActive;

  /// Số nơi đang dùng dòng này (ví dụ số đơn của khách). null = đang đếm.
  final int? usageCount;

  /// Ví dụ: "Khách đã có 3 đơn hàng nên không xóa được. Hãy chọn Ngừng dùng."
  final String inUseHint;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final inUse = (usageCount ?? 1) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onToggleActive,
            icon: Icon(isActive ? Icons.pause_circle_outline : Icons.play_circle_outline),
            label: Text(isActive ? 'Ngừng dùng' : 'Dùng lại'),
          ),
        ),
        const SizedBox(height: 12),
        if (usageCount != null && inUse)
          Text(inUseHint, style: TextStyle(color: colors.onSurfaceVariant))
        else if (usageCount != null)
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: colors.error),
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa'),
            ),
          ),
      ],
    );
  }
}
