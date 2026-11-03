import 'package:flutter/material.dart';

/// TIÊU ĐỀ MỤC THU GỌN DÙNG CHUNG – dạng NÚT KHUNG: viền bo góc, nền nhạt, cao ≥ 48px, biểu tượng
/// bên trái, tiêu đề + số lượng (nếu có), mũi tên ▼ bên phải xoay khi mở / đóng, CẢ KHUNG bấm được,
/// có hiệu ứng khi bấm. MỌI mục thu gọn trong app phải dùng widget này (CLAUDE.md).
///
/// Điều khiển từ ngoài ([expanded] + [onTap]) – dùng khi nội dung do màn cha tự dựng (ví dụ danh
/// sách dài dựng lười). Muốn tự giữ trạng thái mở / đóng thì dùng [CollapsibleSection].
class CollapsibleHeader extends StatelessWidget {
  const CollapsibleHeader({
    super.key,
    required this.expanded,
    required this.onTap,
    this.title,
    this.titleWidget,
    this.icon,
    this.count,
    this.background,
    this.foreground,
  }) : assert(title != null || titleWidget != null);

  final bool expanded;
  final VoidCallback onTap;

  /// Tiêu đề chữ (in đậm). Hoặc [titleWidget] cho nội dung tiêu đề phức tạp (ví dụ nhóm đợt).
  final String? title;
  final Widget? titleWidget;
  final IconData? icon;

  /// Số lượng hiện trong ô tròn nhỏ cạnh tiêu đề (null = không hiện).
  final int? count;

  /// Nền khung (mặc định nền nhạt của theme) – ví dụ màu đợt cho tiêu đề nhóm đợt.
  final Color? background;

  /// Màu chữ / biểu tượng (mặc định chữ của theme).
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fg = foreground ?? colors.onSurface;
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      expanded: expanded,
      child: Material(
        color: background ?? colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  if (icon != null) ...[Icon(icon, color: fg), const SizedBox(width: 10)],
                  Expanded(
                    child:
                        titleWidget ??
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              title!,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: fg),
                            ),
                            if (count != null) _CountBadge(count!),
                          ],
                        ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more, color: fg, semanticLabel: expanded ? 'Thu gọn' : 'Mở'),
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

/// Mục thu gọn TỰ GIỮ trạng thái mở / đóng: [CollapsibleHeader] + nội dung [children] (chỉ dựng khi
/// mở). Đặt [key] cố định nếu mục nằm giữa danh sách có mục ẩn hiện (giữ trạng thái mở).
class CollapsibleSection extends StatefulWidget {
  const CollapsibleSection({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.count,
    this.initiallyExpanded = false,
    this.background,
  });

  final String title;
  final List<Widget> children;
  final IconData? icon;
  final int? count;
  final bool initiallyExpanded;
  final Color? background;

  @override
  State<CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<CollapsibleSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CollapsibleHeader(
            title: widget.title,
            icon: widget.icon,
            count: widget.count,
            background: widget.background,
            expanded: _expanded,
            onTap: () => setState(() => _expanded = !_expanded),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(12)),
      child: Text(
        '$count',
        style: TextStyle(color: colors.onSecondaryContainer, fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}
