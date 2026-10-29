import 'package:flutter/material.dart';

import '../../../core/calc/batch_calc.dart';

/// Nhãn trạng thái đợt có màu.
class BatchStatusChip extends StatelessWidget {
  const BatchStatusChip(this.status, {super.key});

  final BatchStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      BatchStatus.collecting => (Colors.blue.shade50, Colors.blue.shade800),
      BatchStatus.cooking => (Colors.deepOrange.shade50, Colors.deepOrange.shade800),
      BatchStatus.delivering => (Colors.purple.shade50, Colors.purple.shade800),
      BatchStatus.completed => (Colors.green.shade50, Colors.green.shade800),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Màu cam của "Đơn đặt thêm" (CLAUDE.md 4.5).
final lateAdditionColor = Colors.orange.shade800;
final lateAdditionBackground = Colors.orange.shade50;

/// Nhãn cam "Đơn đặt thêm".
class LateAdditionChip extends StatelessWidget {
  const LateAdditionChip({super.key, this.label = 'Đơn đặt thêm'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: Colors.orange.shade100, borderRadius: BorderRadius.circular(8)),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, color: Colors.orange.shade900, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Nút bước tiếp theo của đợt.
String? nextStepLabel(BatchStatus status) => switch (status) {
  BatchStatus.collecting => 'Bắt đầu nấu',
  BatchStatus.cooking => 'Bắt đầu giao',
  BatchStatus.delivering => 'Hoàn thành',
  BatchStatus.completed => null,
};
