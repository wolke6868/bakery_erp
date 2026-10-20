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
Future<PickerResult<T>?> showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T item) nameOf,
  String Function(T item)? subtitleOf,
  Widget? Function(T item)? trailingOf,
  String searchHint = 'Tìm…',
  String emptyText = 'Không có mục nào.',
  String? createLabel,
}) {
  return showModalBottomSheet<PickerResult<T>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => _PickerSheet<T>(
      title: title,
      items: [...items]..sort((a, b) => compareVietnamese(nameOf(a), nameOf(b))),
      nameOf: nameOf,
      subtitleOf: subtitleOf,
      trailingOf: trailingOf,
      searchHint: searchHint,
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
    required this.searchHint,
    required this.emptyText,
    required this.createLabel,
  });

  final String title;
  final List<T> items;
  final String Function(T item) nameOf;
  final String Function(T item)? subtitleOf;
  final Widget? Function(T item)? trailingOf;
  final String searchHint;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = widget.items
        .where((item) => matchesSearch(_search.text, texts: [widget.nameOf(item)]))
        .toList();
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
              child: visible.isEmpty
                  ? CatalogEmptyState(icon: Icons.search_off, message: widget.emptyText)
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                      itemBuilder: (context, i) {
                        final item = visible[i];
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
