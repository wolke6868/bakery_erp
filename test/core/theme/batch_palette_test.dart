// Test GIỮ LẠI: màu đợt – chọn tự động, màu suy ra ổn định, độ tương phản chữ.
import 'dart:math';

import 'package:bakery_erp/core/theme/batch_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('chọn màu cho đợt mới (ngẫu nhiên, người dùng không chọn)', () {
    test('ngẫu nhiên nhưng KHÔNG trùng màu các đợt đang chạy (thử 200 lần, nhiều hạt giống)', () {
      const used = [0, 1, 2, 7];
      for (var seed = 0; seed < 200; seed++) {
        final c = pickBatchColor(used, random: Random(seed));
        expect(used.contains(c), isFalse, reason: 'seed $seed → $c');
        expect(c, inInclusiveRange(0, 9));
      }
    });

    test('thật sự ngẫu nhiên: các lần chọn ra nhiều màu trống khác nhau', () {
      final picked = {
        for (var seed = 0; seed < 200; seed++) pickBatchColor(const [0, 1, 2], random: Random(seed)),
      };
      expect(picked, {3, 4, 5, 6, 7, 8, 9}); // đủ 7 màu trống, không màu đang dùng
    });

    test('liên tiếp tạo 10 đợt → 10 màu khác nhau', () {
      final used = <int>[];
      for (var i = 0; i < batchPalette.length; i++) {
        used.add(pickBatchColor(used, paletteSize: batchPalette.length, random: Random(i)));
      }
      expect(used.toSet(), hasLength(batchPalette.length));
    });

    test('còn đúng 1 màu trống → chọn màu đó', () {
      expect(pickBatchColor(const [0, 1, 2, 3, 4, 5, 6, 8, 9], random: Random(1)), 7);
    });

    test('hết màu trống → ngẫu nhiên trong các màu ít dùng nhất', () {
      final all = List.generate(10, (i) => i);
      final picked = {
        for (var seed = 0; seed < 200; seed++) pickBatchColor([...all, 0, 1, 5], random: Random(seed)),
      };
      // Màu 0, 1, 5 đang dùng 2 lần → không được chọn; 7 màu còn lại dùng 1 lần.
      expect(picked, {2, 3, 4, 6, 7, 8, 9});
    });
  });

  group('màu suy ra cho đợt cũ (color_index null)', () {
    test('ổn định: cùng id → cùng màu, giá trị cố định (không phụ thuộc web / máy)', () {
      expect(fallbackColorIndex('abc'), 0x1A47E90B % 10); // FNV-1a 32-bit chuẩn của "abc"
      expect(
        fallbackColorIndex('7b0c2c1e-1111-4a4a-9999-000000000001'),
        fallbackColorIndex('7b0c2c1e-1111-4a4a-9999-000000000001'),
      );
    });

    test('trong bảng màu và các id khác nhau không dồn về 1 màu', () {
      final colors = {for (var i = 0; i < 50; i++) fallbackColorIndex('batch-$i')};
      expect(colors.every((c) => c >= 0 && c < 10), isTrue);
      expect(colors.length, greaterThan(5));
    });

    test('đã lưu màu thì dùng màu đã lưu', () {
      expect(effectiveColorIndex('abc', 7), 7);
      expect(effectiveColorIndex('abc', null), fallbackColorIndex('abc'));
    });
  });

  test('chữ đọc rõ trên nền (tương phản ≥ 4.5 : 1)', () {
    const text = Color(0xFF1D1B20); // chữ mặc định theme sáng
    for (final c in [...batchPalette, unassignedColor]) {
      expect(contrast(text, c.header), greaterThanOrEqualTo(4.5), reason: '${c.name} – tiêu đề');
      expect(contrast(text, c.row), greaterThanOrEqualTo(4.5), reason: '${c.name} – dòng');
      expect(contrast(c.ink, c.header), greaterThanOrEqualTo(4.5), reason: '${c.name} – nhãn');
    }
    expect(batchPalette.map((c) => c.header).toSet(), hasLength(batchPalette.length));
  });
}
