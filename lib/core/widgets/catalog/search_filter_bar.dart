import 'package:flutter/material.dart';

/// Bộ lọc danh mục theo cột is_active.
enum ActiveFilter {
  active('Đang dùng'),
  inactive('Đã ngừng');

  const ActiveFilter(this.label);
  final String label;

  bool matches(bool isActive) => this == ActiveFilter.active ? isActive : !isActive;
}

/// Ô tìm kiếm (luôn ở trên) + bộ lọc Đang dùng / Đã ngừng.
class SearchFilterBar extends StatelessWidget {
  const SearchFilterBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.filter,
    required this.onFilterChanged,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ActiveFilter filter;
  final ValueChanged<ActiveFilter> onFilterChanged;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: hintText,
                prefixIcon: const Icon(Icons.search),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa ô tìm',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          controller.clear();
                          onChanged?.call('');
                        },
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<ActiveFilter>(
            segments: [
              for (final f in ActiveFilter.values) ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {filter},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => onFilterChanged(selection.first),
          ),
        ],
      ),
    );
  }
}
