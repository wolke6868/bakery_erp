import 'package:flutter/material.dart';

import '../../utils/vietnamese_text.dart';
import 'catalog_widgets.dart';
import 'search_filter_bar.dart';

/// Danh sách danh mục dùng chung (mẫu chuẩn, CLAUDE.md 3.3):
/// ô tìm (không cần dấu) + lọc Đang dùng / Đã ngừng luôn ở trên, sắp xếp tên
/// theo tiếng Việt, thông báo khi trống, nút "+" nổi để thêm.
///
/// [stream] phải giữ nguyên giữa các lần dựng lại (tạo 1 lần ở widget cha).
class CatalogList<T> extends StatefulWidget {
  const CatalogList({
    super.key,
    required this.stream,
    required this.nameOf,
    required this.isActiveOf,
    required this.searchTextsOf,
    required this.itemBuilder,
    required this.entityLabel,
    required this.searchHint,
    required this.emptyIcon,
    required this.onAdd,
    this.searchPhonesOf,
    this.filters = const [],
  });

  /// Bộ lọc phụ (không bắt buộc), hiện thành hàng nút "Tất cả / …" dưới ô tìm.
  final List<CatalogFilter<T>> filters;

  final Stream<List<T>> stream;
  final String Function(T item) nameOf;
  final bool Function(T item) isActiveOf;

  /// Các trường chữ để tìm (không cần dấu).
  final List<String?> Function(T item) searchTextsOf;

  /// Các trường số điện thoại để tìm theo số (không bắt buộc).
  final List<String?> Function(T item)? searchPhonesOf;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Ví dụ "khách", "nguyên liệu" (dùng trong câu thông báo).
  final String entityLabel;
  final String searchHint;
  final IconData emptyIcon;
  final VoidCallback onAdd;

  @override
  State<CatalogList<T>> createState() => _CatalogListState<T>();
}

class _CatalogListState<T> extends State<CatalogList<T>> {
  final _search = TextEditingController();
  ActiveFilter _filter = ActiveFilter.active;

  /// Bộ lọc phụ đang chọn (null = Tất cả).
  CatalogFilter<T>? _extra;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<T> _visible(List<T> all) {
    final query = _search.text;
    return all
        .where((item) => _filter.matches(widget.isActiveOf(item)))
        .where((item) => _extra?.test(item) ?? true)
        .where(
          (item) => matchesSearch(
            query,
            texts: widget.searchTextsOf(item),
            phones: widget.searchPhonesOf?.call(item) ?? const [],
          ),
        )
        .toList()
      ..sort((a, b) => compareVietnamese(widget.nameOf(a), widget.nameOf(b)));
  }

  String _emptyMessage(List<T> all) {
    final label = widget.entityLabel;
    if (_search.text.trim().isNotEmpty) return 'Không tìm thấy $label phù hợp.';
    if (_filter == ActiveFilter.inactive) return 'Không có $label nào đã ngừng.';
    if (all.isEmpty) return 'Chưa có $label nào.\nBấm nút + để thêm.';
    return 'Không có $label nào đang dùng.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          SearchFilterBar(
            controller: _search,
            hintText: widget.searchHint,
            filter: _filter,
            onFilterChanged: (f) => setState(() => _filter = f),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.filters.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  for (final f in [null, ...widget.filters])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f?.label ?? 'Tất cả'),
                        selected: _extra == f,
                        onSelected: (_) => setState(() => _extra = f),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: StreamBuilder(
              stream: widget.stream,
              builder: (context, snapshot) {
                final all = snapshot.data;
                if (all == null) return const Center(child: CircularProgressIndicator());
                final visible = _visible(all);
                if (visible.isEmpty) {
                  return CatalogEmptyState(icon: widget.emptyIcon, message: _emptyMessage(all));
                }
                return ListView.separated(
                  // Chừa chỗ để nút "+" không che dòng cuối.
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                  itemBuilder: (context, i) => widget.itemBuilder(context, visible[i]),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Thêm ${widget.entityLabel}',
        onPressed: widget.onAdd,
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// Một lựa chọn của bộ lọc phụ trong [CatalogList].
class CatalogFilter<T> {
  const CatalogFilter(this.label, this.test);
  final String label;
  final bool Function(T item) test;
}

/// Một dòng trong danh sách danh mục: chữ cái đầu trong vòng tròn, tên (kèm nhãn
/// "Đã ngừng" nếu có), dòng phụ, mũi tên.
class CatalogTile extends StatelessWidget {
  const CatalogTile({
    super.key,
    required this.name,
    required this.isActive,
    required this.onTap,
    this.subtitle,
    this.leadingIcon,
    this.badges = const [],
  });

  final String name;
  final bool isActive;
  final String? subtitle;

  /// Nhãn nhỏ hiện dưới dòng phụ (ví dụ "Chưa có công thức").
  final List<Widget> badges;

  /// Biểu tượng thay cho chữ cái đầu (không bắt buộc).
  final IconData? leadingIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return ListTile(
      minTileHeight: 64,
      leading: CircleAvatar(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: leadingIcon != null ? Icon(leadingIcon) : Text(initial),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (!isActive) ...[const SizedBox(width: 8), const InactiveChip()],
        ],
      ),
      subtitle: _buildSubtitle(),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget? _buildSubtitle() {
    final text = (subtitle == null || subtitle!.isEmpty)
        ? null
        : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis);
    if (badges.isEmpty) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?text,
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 4, children: badges),
      ],
    );
  }
}

/// Nhãn cảnh báo màu cam (ví dụ "Chưa có công thức", "Nguyên liệu đã ngừng dùng").
class WarningChip extends StatelessWidget {
  const WarningChip(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.orange.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
    );
  }
}
