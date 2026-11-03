// MÀU ĐỢT BÁNH (bước 3.4 – góp ý): bảng màu PASTEL NHẠT dùng chung.
// Mỗi màu có 2 tông nền: tiêu đề (đậm hơn chút) và dòng (nhạt hơn) + 1 màu chữ đậm cùng
// tông cho nhãn. Chữ thường (màu chữ mặc định của theme sáng) trên 2 tông nền luôn đủ
// tương phản. Không dùng cam / đỏ (cam dành cho "Đơn đặt thêm", đỏ cho lỗi / quá hẹn),
// không dùng xám (dành cho "Chưa gán đợt").

import 'dart:math';

import 'package:flutter/material.dart';

/// Một màu đợt.
class BatchColor {
  const BatchColor({required this.name, required this.header, required this.row, required this.ink});

  /// Tên màu (cho ô chọn màu, trình đọc màn hình).
  final String name;

  /// Tông tiêu đề nhóm / thẻ đợt / nhãn tên đợt (đậm hơn chút).
  final Color header;

  /// Tông dòng đơn trong nhóm (nhạt hơn).
  final Color row;

  /// Màu chữ đậm cùng tông (chữ trên nhãn tên đợt, viền ô chọn màu).
  final Color ink;
}

/// Bảng màu đợt (chỉ số = batches.color_index).
final List<BatchColor> batchPalette = [
  BatchColor(name: 'Xanh dương', header: Colors.blue.shade100, row: Colors.blue.shade50, ink: Colors.blue.shade900),
  BatchColor(name: 'Xanh lá', header: Colors.green.shade100, row: Colors.green.shade50, ink: Colors.green.shade900),
  BatchColor(name: 'Tím', header: Colors.purple.shade100, row: Colors.purple.shade50, ink: Colors.purple.shade900),
  BatchColor(name: 'Xanh ngọc', header: Colors.teal.shade100, row: Colors.teal.shade50, ink: Colors.teal.shade900),
  BatchColor(name: 'Hồng', header: Colors.pink.shade100, row: Colors.pink.shade50, ink: Colors.pink.shade900),
  BatchColor(name: 'Chàm', header: Colors.indigo.shade100, row: Colors.indigo.shade50, ink: Colors.indigo.shade900),
  BatchColor(name: 'Xanh trời', header: Colors.cyan.shade100, row: Colors.cyan.shade50, ink: Colors.cyan.shade900),
  BatchColor(
    name: 'Xanh nõn chuối',
    header: Colors.lightGreen.shade100,
    row: Colors.lightGreen.shade50,
    ink: Colors.lightGreen.shade900,
  ),
  BatchColor(
    name: 'Tím đậm',
    header: Colors.deepPurple.shade100,
    row: Colors.deepPurple.shade50,
    ink: Colors.deepPurple.shade900,
  ),
  BatchColor(name: 'Vàng', header: Colors.yellow.shade200, row: Colors.yellow.shade50, ink: Colors.brown.shade900),
];

/// Màu CỐ ĐỊNH của nhóm "Chưa gán đợt" (không nằm trong bảng màu đợt).
final BatchColor unassignedColor = BatchColor(
  name: 'Xám',
  header: Colors.grey.shade300,
  row: Colors.grey.shade100,
  ink: Colors.grey.shade900,
);

/// Màu của chỉ số [index] (ngoài khoảng → quay vòng).
BatchColor batchColorAt(int index) => batchPalette[index % batchPalette.length];

/// Màu suy ra ỔN ĐỊNH từ id đợt cho đợt cũ chưa có color_index (không bị trắng).
/// Dùng băm FNV-1a tự viết – KHÔNG dùng String.hashCode (khác nhau giữa web / máy ảo Dart).
int fallbackColorIndex(String batchId, {int paletteSize = 10}) {
  var hash = 0x811c9dc5;
  for (final unit in batchId.codeUnits) {
    hash ^= unit;
    // hash × 16777619 (0x01000193) mod 2^32, tách làm 2 phần để không vượt 2^53 trên web
    // (số nguyên JavaScript) → kết quả giống hệt nhau trên web và trong test.
    hash = (hash * 0x193 + ((hash << 24) & 0xffffffff)) & 0xffffffff;
  }
  return hash % paletteSize;
}

/// Màu đang dùng của 1 đợt: màu đã lưu, hoặc màu suy ra từ id.
int effectiveColorIndex(String batchId, int? colorIndex, {int paletteSize = 10}) =>
    colorIndex != null && colorIndex >= 0
    ? colorIndex % paletteSize
    : fallbackColorIndex(batchId, paletteSize: paletteSize);

/// Chọn màu cho ĐỢT MỚI (người dùng KHÔNG chọn màu): NGẪU NHIÊN 1 màu CHƯA được dùng bởi
/// các đợt chưa Hoàn thành ([usedByOpenBatches] – màu đang dùng của từng đợt); hết màu trống
/// thì ngẫu nhiên trong các màu ít dùng nhất. [random]: chỉ truyền khi test.
int pickBatchColor(Iterable<int> usedByOpenBatches, {int paletteSize = 10, Random? random}) {
  final counts = List.filled(paletteSize, 0);
  for (final i in usedByOpenBatches) {
    counts[i % paletteSize]++;
  }
  final least = counts.reduce(min);
  final candidates = [
    for (var i = 0; i < paletteSize; i++)
      if (counts[i] == least) i,
  ];
  return candidates[(random ?? Random()).nextInt(candidates.length)];
}
