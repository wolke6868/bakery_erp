// Test GIỮ LẠI: chi phí khác của đợt (bước 5.2) – chia tiền theo số bánh, tên chọn nhanh.
import 'package:bakery_erp/core/calc/expense_calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('chia chi phí cho nhiều đợt theo số bánh', () {
    test('theo tỷ lệ số bánh, tổng khớp đúng', () {
      final s = splitExpenseByItems(300000, ['A', 'B'], (b) => b == 'A' ? 200 : 100);
      expect(s, {'A': 200000, 'B': 100000});
    });

    test('làm tròn: phần lẻ dồn vào đợt nhiều bánh nhất; tổng luôn khớp', () {
      final s = splitExpenseByItems(100000, ['A', 'B', 'C'], (b) => {'A': 10, 'B': 30, 'C': 20}[b]!);
      // 16.666,67 / 50.000 / 33.333,33 → làm tròn xuống 16.666 / 50.000 / 33.333, dư 1 đ vào B.
      expect(s, {'A': 16666, 'B': 50001, 'C': 33333});
      expect(s.values.fold(0, (a, b) => a + b), 100000);
      for (final total in [1, 7, 99999, 123457]) {
        final x = splitExpenseByItems(total, ['A', 'B', 'C'], (b) => {'A': 3, 'B': 7, 'C': 11}[b]!);
        expect(x.values.fold(0, (a, b) => a + b), total, reason: '$total');
      }
    });

    test('đợt 0 bánh không nhận tiền khi đợt khác có bánh', () {
      final s = splitExpenseByItems(90000, ['A', 'B'], (b) => b == 'A' ? 0 : 50);
      expect(s, {'A': 0, 'B': 90000});
    });

    test('mọi đợt 0 bánh → chia đều; lẻ dồn vào đợt đứng trước', () {
      expect(splitExpenseByItems(100000, ['A', 'B', 'C'], (_) => 0), {'A': 33334, 'B': 33333, 'C': 33333});
      expect(splitExpenseByItems(50000, ['A'], (_) => 0), {'A': 50000});
    });

    test('bằng số bánh → lẻ dồn vào đợt đứng trước; không có đợt → rỗng', () {
      expect(splitExpenseByItems(10, ['A', 'B', 'C'], (_) => 5), {'A': 4, 'B': 3, 'C': 3});
      expect(splitExpenseByItems(10, const [], (_) => 1), isEmpty);
    });
  });

  group('tên chi phí', () {
    test('chọn nhanh = mặc định + tên đã dùng, bỏ trùng không phân biệt hoa thường, bỏ hậu tố chia', () {
      final names = mergeExpenseNames(['gas', 'Thuê nồi', 'thuê  nồi ', 'Gas (chia 3 đợt)', 'Ăn trưa', '']);
      expect(names.take(6), defaultExpenseNames);
      // Trùng chỉ giữ 1 cách viết (cách gặp trước).
      expect(names.skip(6).map((n) => n.toLowerCase()), ['ăn trưa', 'thuê nồi']);
    });

    test('tên dòng chia: "Gas (chia 2 đợt)"; 1 đợt giữ nguyên; không lặp hậu tố', () {
      expect(splitExpenseName('Gas', 2), 'Gas (chia 2 đợt)');
      expect(splitExpenseName(' Gas ', 1), 'Gas');
      expect(splitExpenseName('Gas (chia 2 đợt)', 3), 'Gas (chia 3 đợt)');
      expect(stripSplitSuffix('Công nấu (chia 4 đợt)'), 'Công nấu');
    });
  });
}
