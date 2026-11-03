// CHI PHÍ KHÁC CỦA ĐỢT (bước 5.2) – hàm thuần, không phụ thuộc giao diện / database.
//
// QUYẾT ĐỊNH ĐÃ CHỐT:
// - "Chia cho nhiều đợt": tổng tiền chia theo SỐ BÁNH hợp lệ của mỗi đợt; mọi đợt 0 bánh → chia đều.
//   Tổng các phần KHỚP ĐÚNG tổng nhập: mỗi phần làm tròn xuống, phần lẻ dồn vào đợt nhiều bánh nhất
//   (bằng nhau → đợt đứng trước). Lưu 1 dòng cho MỖI đợt, tên "Gas (chia 2 đợt)".
// - Tên chọn nhanh: mặc định + tên cửa hàng đã từng dùng (không trùng, không phân biệt hoa thường).

import '../utils/vietnamese_text.dart';

/// Tên chi phí chọn nhanh mặc định.
const defaultExpenseNames = ['Gas', 'Củi', 'Công nấu', 'Túi/hộp đựng', 'Xe chở', 'Điện nước'];

/// Danh sách tên chọn nhanh = mặc định (giữ thứ tự) + tên đã dùng (theo tên tiếng Việt), bỏ trùng
/// không phân biệt hoa thường / khoảng trắng thừa; bỏ hậu tố " (chia N đợt)" của dòng chia.
List<String> mergeExpenseNames(Iterable<String> used) {
  final seen = <String>{};
  final result = <String>[];
  void add(String name) {
    final clean = cleanName(stripSplitSuffix(name));
    if (clean.isEmpty) return;
    if (seen.add(nameKey(clean))) result.add(clean);
  }

  defaultExpenseNames.forEach(add);
  (used.toList()..sort(compareVietnamese)).forEach(add);
  return result;
}

final _splitSuffix = RegExp(r'\s*\(chia \d+ đợt\)$');

/// "Gas (chia 2 đợt)" → "Gas".
String stripSplitSuffix(String name) => name.replaceFirst(_splitSuffix, '');

/// Tên dòng chi phí khi chia cho [batchCount] đợt: "Gas (chia 2 đợt)" (1 đợt → giữ nguyên).
String splitExpenseName(String name, int batchCount) {
  final clean = cleanName(stripSplitSuffix(name));
  return batchCount > 1 ? '$clean (chia $batchCount đợt)' : clean;
}

/// Chia [total] (VND) cho các đợt [batchIds] theo số bánh hợp lệ [itemsOf]. Mọi đợt 0 bánh → chia
/// đều. Tổng các phần đúng bằng [total]; phần lẻ dồn vào đợt nhiều bánh nhất (bằng nhau → đứng trước).
Map<String, int> splitExpenseByItems(int total, List<String> batchIds, int Function(String batchId) itemsOf) {
  if (batchIds.isEmpty) return const {};
  final items = [for (final b in batchIds) itemsOf(b) > 0 ? itemsOf(b) : 0];
  final sum = items.fold(0, (a, b) => a + b);
  final shares = <int>[
    for (var i = 0; i < batchIds.length; i++) sum > 0 ? total * items[i] ~/ sum : total ~/ batchIds.length,
  ];
  var biggest = 0;
  for (var i = 1; i < items.length; i++) {
    if (items[i] > items[biggest]) biggest = i;
  }
  shares[biggest] += total - shares.fold(0, (a, b) => a + b);
  return {for (var i = 0; i < batchIds.length; i++) batchIds[i]: shares[i]};
}
