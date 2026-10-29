import 'package:flutter/material.dart';

/// Một cột của [StripedTable].
class StripedColumn {
  const StripedColumn(this.label, {this.numeric = false, this.flex, this.headerColor});

  final String label;

  /// Cột số: căn phải.
  final bool numeric;

  /// Chiều rộng theo tỷ lệ (chữ dài tự xuống dòng). null: cột chữ = 1 phần;
  /// cột số = vừa đủ nội dung.
  final int? flex;

  /// Màu chữ tiêu đề (ví dụ cam cho cột "Thêm").
  final Color? headerColor;
}

/// Bảng dùng chung (Đợt bánh, sau này Đi chợ, Lời/lỗ, Báo cáo): kẻ hàng ngang,
/// tiêu đề in đậm, các dòng xen kẽ 2 màu nền. Cột số căn phải; tên dài tự xuống dòng
/// (không tràn ở điện thoại 390px, chữ to 130%).
class StripedTable extends StatelessWidget {
  const StripedTable({super.key, required this.columns, required this.rows, this.cellStyle});

  final List<StripedColumn> columns;

  /// Mỗi dòng là danh sách chữ, cùng số phần tử với [columns].
  final List<List<String>> rows;

  /// Kiểu chữ riêng cho ô (dòng [row], cột [col]); null = mặc định.
  final TextStyle? Function(int row, int col)? cellStyle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final line = BorderSide(color: colors.outlineVariant);

    Widget cell(String text, StripedColumn col, TextStyle? style) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Text(text, textAlign: col.numeric ? TextAlign.right : TextAlign.left, style: style),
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
          for (var r = 0; r < rows.length; r++)
            TableRow(
              decoration: BoxDecoration(color: r.isOdd ? colors.surfaceContainerLow : colors.surface),
              children: [for (var c = 0; c < columns.length; c++) cell(rows[r][c], columns[c], cellStyle?.call(r, c))],
            ),
        ],
      ),
    );
  }
}
