import 'package:flutter/material.dart';

/// Hộp cảnh báo nền vàng: mỗi dòng có biểu tượng Material cảnh báo (giao diện không dùng emoji).
/// Dùng cho cảnh báo thiếu dữ liệu (Lời / lỗ, Báo cáo…).
class WarningBox extends StatelessWidget {
  const WarningBox(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final ink = Colors.brown.shade900;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1, right: 8),
                    child: Icon(Icons.warning_amber_rounded, size: 18, color: ink),
                  ),
                  Expanded(
                    child: Text(l, style: TextStyle(color: ink)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
