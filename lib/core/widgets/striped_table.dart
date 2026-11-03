import 'package:flutter/material.dart';

import '../utils/vietnamese_text.dart';

/// QUY TẮC SẮP XẾP DÙNG CHUNG cho mọi bảng tổng nguyên liệu (Nguyên liệu dự kiến của Đợt,
/// Thử tính, sau này Đi chợ / Báo cáo): nguyên liệu GHIM (Nguyên liệu chính) đứng đầu,
/// phần còn lại – và trong nhóm ghim – sắp theo tên tiếng Việt.
List<T> sortPinnedThenName<T>(
  Iterable<T> items, {
  required bool Function(T item) isPinned,
  required String Function(T item) nameOf,
}) {
  return [...items]..sort((a, b) {
    final pa = isPinned(a);
    final pb = isPinned(b);
    if (pa != pb) return pa ? -1 : 1;
    return compareVietnamese(nameOf(a), nameOf(b));
  });
}

/// Một cột của [StripedTable].
class StripedColumn {
  const StripedColumn(this.label, {this.numeric = false, this.flex, this.headerColor, this.align});

  final String label;

  /// Cột số: căn phải (trừ khi [align] khác).
  final bool numeric;

  /// Chiều rộng theo tỷ lệ (chữ dài tự xuống dòng). null: cột chữ = 1 phần;
  /// cột số = vừa đủ nội dung.
  final int? flex;

  /// Màu chữ tiêu đề (ví dụ cam cho cột "Thêm").
  final Color? headerColor;

  /// Căn chữ cả tiêu đề lẫn ô (ví dụ [TextAlign.center]). null: số căn phải, chữ căn trái.
  final TextAlign? align;

  TextAlign get textAlign => align ?? (numeric ? TextAlign.right : TextAlign.left);
}

/// Bảng dùng chung (Thử tính, Đợt bánh, sau này Đi chợ, Lời/lỗ, Báo cáo): kẻ hàng ngang,
/// tiêu đề in đậm, các dòng xen kẽ 2 màu nền. Cột số căn phải; tên dài tự xuống dòng
/// (không tràn ở điện thoại 390px, chữ to 130%).
class StripedTable extends StatelessWidget {
  const StripedTable({
    super.key,
    required this.columns,
    required this.rows,
    this.cellStyle,
    this.boldRows = const {},
    this.sectionBefore = const {},
    this.rowIcons = const {},
  });

  final List<StripedColumn> columns;

  /// Mỗi dòng là danh sách chữ, cùng số phần tử với [columns].
  final List<List<String>> rows;

  /// Kiểu chữ riêng cho ô (dòng [row], cột [col]); null = mặc định.
  final TextStyle? Function(int row, int col)? cellStyle;

  /// Dòng in đậm cả dòng (ví dụ nguyên liệu ghim).
  final Set<int> boldRows;

  /// Dòng phân cách mảnh có chữ, đặt TRƯỚC dòng số [key] (ví dụ {5: 'Vật tư'}).
  final Map<int, String> sectionBefore;

  /// Biểu tượng Material nhỏ trước chữ ô ĐẦU của dòng [key] (ví dụ Icons.push_pin cho nguyên liệu ghim).
  /// Giao diện không dùng emoji.
  final Map<int, IconData> rowIcons;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final line = BorderSide(color: colors.outlineVariant);

    Widget cell(String text, StripedColumn col, TextStyle? style, {IconData? icon}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: icon == null
          ? Text(text, textAlign: col.textAlign, style: style)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 2, right: 4), child: Icon(icon, size: 16)),
                Expanded(
                  child: Text(text, textAlign: col.textAlign, style: style),
                ),
              ],
            ),
    );

    TableRow section(String label) => TableRow(
      decoration: BoxDecoration(color: colors.surfaceContainerHigh),
      children: [
        for (var c = 0; c < columns.length; c++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: c == 0
                ? Text(
                    label,
                    style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: colors.onSurfaceVariant),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Table(
        columnWidths: {
          for (var i = 0; i < columns.length; i++)
            i: columns[i].flex != null
                ? FlexColumnWidth(columns[i].flex!.toDouble())
                : (columns[i].numeric ? const IntrinsicColumnWidth() : const FlexColumnWidth()),
        },
        border: TableBorder(top: line, bottom: line, horizontalInside: line),
        children: [
          TableRow(
            decoration: BoxDecoration(color: colors.surfaceContainerHighest),
            children: [
              for (final col in columns)
                cell(
                  col.label,
                  col,
                  textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: col.headerColor),
                ),
            ],
          ),
          for (var r = 0; r < rows.length; r++) ...[
            if (sectionBefore[r] case final label?) section(label),
            TableRow(
              decoration: BoxDecoration(color: r.isOdd ? colors.surfaceContainerLow : colors.surface),
              children: [
                for (var c = 0; c < columns.length; c++)
                  cell(
                    rows[r][c],
                    columns[c],
                    boldRows.contains(r)
                        ? (cellStyle?.call(r, c) ?? const TextStyle()).copyWith(fontWeight: FontWeight.w800)
                        : cellStyle?.call(r, c),
                    icon: c == 0 ? rowIcons[r] : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
