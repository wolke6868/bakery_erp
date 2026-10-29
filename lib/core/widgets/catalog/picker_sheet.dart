import 'package:flutter/material.dart';

import '../../utils/vietnamese_text.dart';
import 'catalog_widgets.dart';

/// Kết quả bảng chọn: chọn 1 dòng ([item]) hoặc bấm "Tạo mới" ([createName] = chữ đang tìm).
class PickerResult<T> {
  const PickerResult.item(T this.item) : createName = null;
  const PickerResult.create(String this.createName) : item = null;

  final T? item;
  final String? createName;
}

/// Bảng chọn trượt từ dưới lên: ô tìm không dấu + danh sách sắp xếp tiếng Việt
/// + lối tắt "Tạo mới" (không bắt buộc). Trả về null nếu đóng mà không chọn.
///
/// [groupOf] (không bắt buộc): chia danh sách thành nhóm có tiêu đề, theo thứ tự
/// [groupOrder] (nhóm không có trong [groupOrder] xếp cuối).
Future<PickerResult<T>?> showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T item) nameOf,
  String Function(T item)? subtitleOf,
  Widget? Function(T item)? trailingOf,
  String Function(T item)? groupOf,
  List<String> groupOrder = const [],
  String? Function(T item)? phoneOf,
  String searchHint = 'Tìm…',
  String emptyText = 'Không có mục nào.',
  String? createLabel,
}) {
  int groupIndex(T item) {
    if (groupOf == null) return 0;
    final i = groupOrder.indexOf(groupOf(item));
    return i < 0 ? groupOrder.length : i;
  }

  final sorted = [...items]
    ..sort((a, b) {
      final byGroup = groupIndex(a).compareTo(groupIndex(b));
      return byGroup != 0 ? byGroup : compareVietnamese(nameOf(a), nameOf(b));
    });

  return showModalBottomSheet<PickerResult<T>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _PickerSheet<T>(
      title: title,
      items: sorted,
      nameOf: nameOf,
      subtitleOf: subtitleOf,
      trailingOf: trailingOf,
      groupOf: groupOf,
      searchHint: searchHint,
      phoneOf: phoneOf,
      emptyText: emptyText,
      createLabel: createLabel,
    ),
  );
}

class _PickerSheet<T> extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.items,
    required this.nameOf,
    required this.subtitleOf,
    required this.trailingOf,
    required this.groupOf,
    required this.searchHint,
    required this.phoneOf,
    required this.emptyText,
    required this.createLabel,
  });

  final String title;
  final List<T> items;
  final String Function(T item) nameOf;
  final String Function(T item)? subtitleOf;
  final Widget? Function(T item)? trailingOf;
  final String Function(T item)? groupOf;
  final String searchHint;

  /// Số điện thoại để tìm theo số (không bắt buộc).
  final String? Function(T item)? phoneOf;
  final String emptyText;
  final String? createLabel;

  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Danh sách đã lọc, chèn tiêu đề nhóm (String) trước mỗi nhóm.
  List<Object?> _entries() {
    final visible = widget.items
        .where(
          (item) => matchesSearch(
            _search.text,
            texts: [widget.nameOf(item)],
            phones: [widget.phoneOf?.call(item)],
          ),
        )
        .toList();
    final groupOf = widget.groupOf;
    if (groupOf == null) return visible;
    final entries = <Object?>[];
    String? current;
    for (final item in visible) {
      final group = groupOf(item);
      if (group != current) {
        entries.add(_Header(group));
        current = group;
      }
      entries.add(item);
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _entries();
    return SizedBox(
      // Cao 85% màn hình, chừa chỗ cho bàn phím.
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(widget.title, style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            if (widget.createLabel != null)
              ListTile(
                leading: Icon(Icons.add_circle, color: theme.colorScheme.primary),
                title: Text(
                  _search.text.trim().isEmpty
                      ? widget.createLabel!
                      : '${widget.createLabel!} "${_search.text.trim()}"',
                  style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.of(context).pop(PickerResult<T>.create(_search.text.trim())),
              ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? CatalogEmptyState(icon: Icons.search_off, message: widget.emptyText)
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, i) {
                        final entry = entries[i];
                        if (entry is _Header) {
                          return Container(
                            color: theme.colorScheme.surfaceContainerHighest,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: Text(
                              entry.title,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }
                        final item = entry as T;
                        final subtitle = widget.subtitleOf?.call(item);
                        return ListTile(
                          minTileHeight: 56,
                          title: Text(widget.nameOf(item)),
                          subtitle: subtitle == null ? null : Text(subtitle),
                          trailing: widget.trailingOf?.call(item),
                          onTap: () => Navigator.of(context).pop(PickerResult<T>.item(item)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header {
  const _Header(this.title);
  final String title;
}
