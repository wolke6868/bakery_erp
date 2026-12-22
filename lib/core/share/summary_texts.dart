// TIN NHẮN TỔNG KẾT NỘI BỘ (bước 6.2) – hàm thuần, chỉ GHÉP CHỮ từ kết quả có sẵn của batch_calc,
// cooking_calc, purchase_calc, profit_calc, report_calc (KHÔNG tính lại).
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.7):
// - KHÔNG gửi gì cho khách; chỉ gửi bản tổng kết nội bộ vào nhóm Zalo của chủ quán, dạng CHỮ, qua
//   menu chia sẻ của máy (shareOrCopy); không hỗ trợ thì sao chép.
// - Tin nhắn KHÔNG dùng emoji; tiền dạng "1.500.000 đ"; ngày tiếng Việt (vn_date).

import '../calc/batch_calc.dart';
import '../calc/cooking_calc.dart';
import '../calc/profit_calc.dart';
import '../calc/purchase_calc.dart';
import '../calc/recipe_calc.dart';
import '../calc/report_calc.dart';
import '../utils/vietnamese_text.dart';
import '../utils/vn_date.dart';
import '../utils/vn_number.dart';

/// Các phần chọn được của "Tổng kết đợt".
enum SummaryPart {
  orders(1, 'Đơn hàng & số bánh'),
  cooking(2, 'Nấu bánh (đã nấu / còn thiếu)'),
  shopping(3, 'Nguyên liệu còn cần mua'),
  delivery(4, 'Tiến độ giao'),
  money(5, 'Tiền (doanh thu, đã thu, còn phải thu)'),
  profit(6, 'Lời / lỗ');

  const SummaryPart(this.no, this.label);
  final int no;
  final String label;
}

/// Phần tick sẵn theo trạng thái đợt: Lên đơn (1, 3, 5); Nấu bánh (1, 2, 3, 5); Đang giao (1, 4, 5);
/// Hoàn thành (1, 5, 6).
Set<SummaryPart> defaultSummaryParts(BatchStatus status) => switch (status) {
  BatchStatus.collecting => {SummaryPart.orders, SummaryPart.shopping, SummaryPart.money},
  BatchStatus.cooking => {SummaryPart.orders, SummaryPart.cooking, SummaryPart.shopping, SummaryPart.money},
  BatchStatus.delivering => {SummaryPart.orders, SummaryPart.delivery, SummaryPart.money},
  BatchStatus.completed => {SummaryPart.orders, SummaryPart.money, SummaryPart.profit},
};

/// Lưu / đọc lựa chọn dạng "1,3,5" (nhớ trên máy theo trạng thái đợt).
String encodeSummaryParts(Set<SummaryPart> parts) => (parts.map((p) => p.no).toList()..sort()).join(',');

Set<SummaryPart>? decodeSummaryParts(String? value) {
  if (value == null) return null;
  final nos = value.split(',').map((s) => int.tryParse(s.trim())).whereType<int>().toSet();
  return {
    for (final p in SummaryPart.values)
      if (nos.contains(p.no)) p,
  };
}

/// Dữ liệu tổng kết 1 đợt – đều là KẾT QUẢ đã tính sẵn.
class BatchSummaryData {
  const BatchSummaryData({
    required this.name,
    required this.status,
    required this.summary,
    this.expectedDate,
    this.cookingRows = const [],
    this.hasCookingRounds = false,
    this.toBuy,
    this.delivered = 0,
    this.paid = 0,
    this.due = 0,
    this.profit,
  });

  final String name;
  final BatchStatus status;
  final DateTime? expectedDate;

  /// summarizeBatch (chỉ đơn hợp lệ).
  final BatchSummary summary;

  /// cookingRows (Bánh cần nấu + đã nấu).
  final List<CookingRow> cookingRows;
  final bool hasCookingRounds;

  /// Món còn cần mua (lượng CÒN CẦN theo đơn vị gốc); null = chưa tính xong.
  final List<MaterialTotal>? toBuy;

  /// Số đơn hợp lệ đã giao.
  final int delivered;

  /// Đã thu / còn phải thu (đơn hợp lệ).
  final int paid;
  final int due;

  /// Lời / lỗ (profit_calc); null = chưa tính xong.
  final BatchProfit? profit;
}

String _profitLine(int profit) => profit >= 0 ? 'Lời: ${formatVnd(profit)}' : 'Lỗ: ${formatVnd(-profit)}';

/// "Gạo nếp: 51 kg" – số lượng theo ĐƠN VỊ MUA, làm tròn lên (suggestPurchaseQuantity).
String _buyLine(MaterialTotal t) {
  final ing = t.ingredient;
  final f = ing.purchaseFactor;
  if (f != null && f > 0 && ing.purchaseUnit != null) {
    return '${ing.name}: ${suggestPurchaseQuantity(t.quantity, f)} ${ing.purchaseUnit}';
  }
  return '${ing.name}: ${formatVnNumber(t.quantity)} ${ing.baseUnit}';
}

/// Tin nhắn "Tổng kết đợt" gồm các phần [parts]. [nowUtc]: thời điểm tạo (ghi cuối tin).
String batchSummaryText(BatchSummaryData d, Set<SummaryPart> parts, {required DateTime nowUtc}) {
  final today = vnToday(nowUtc);
  final s = d.summary;
  final out = <String>['TỔNG KẾT ĐỢT: ${d.name} (${d.status.label})'];
  if (d.expectedDate != null) out.add('Ngày giao dự kiến: ${formatDueDate(d.expectedDate, null, today: today)}');

  void section(String title, List<String> lines) => out
    ..add('')
    ..add(title)
    ..addAll(lines);

  if (parts.contains(SummaryPart.orders)) {
    section('ĐƠN HÀNG', [
      '- ${s.validOrders} đơn hợp lệ · ${s.totalItems} bánh',
      for (final p in s.products) '- ${p.name}: ${p.total}${p.late > 0 ? ' (đặt thêm ${p.late})' : ''}',
      if (s.toppings.isNotEmpty) '- Topping:',
      for (final t in s.toppings) '  + ${t.name}: ${t.total} phần',
    ]);
  }

  if (parts.contains(SummaryPart.cooking)) {
    final missing = [
      for (final r in d.cookingRows)
        if (r.missing > 0) r,
    ];
    final progress = CookingProgress.of(d.cookingRows);
    final surplus = d.cookingRows.fold<int>(0, (sum, r) => sum + (r.cooked > r.total ? r.cooked - r.total : 0));
    section('NẤU BÁNH', [
      if (!d.hasCookingRounds)
        '- Chưa ghi số đã nấu'
      else if (missing.isEmpty)
        surplus > 0
            ? '- Đã nấu ${progress.needed + surplus} bánh (dư $surplus)'
            : '- Đã nấu đủ ${progress.needed} bánh'
      else ...[
        '- Đã nấu ~${progress.cooked}/${progress.needed} bánh',
        '- Còn thiếu:',
        for (final r in missing) '  + ${r.name}: ${r.missing}',
      ],
    ]);
  }

  if (parts.contains(SummaryPart.shopping)) {
    final list = d.toBuy ?? const <MaterialTotal>[];
    List<MaterialTotal> sorted(IngredientKind kind) => [
      ...list.where((t) => t.ingredient.kind == kind && t.ingredient.isPinned).toList()
        ..sort((a, b) => compareVietnamese(a.ingredient.name, b.ingredient.name)),
      ...list.where((t) => t.ingredient.kind == kind && !t.ingredient.isPinned).toList()
        ..sort((a, b) => compareVietnamese(a.ingredient.name, b.ingredient.name)),
    ];
    final raw = sorted(IngredientKind.raw);
    final packaging = sorted(IngredientKind.packaging);
    section('CẦN MUA', [
      if (raw.isEmpty && packaging.isEmpty) '- Đã mua đủ',
      if (raw.isNotEmpty) '- Nguyên liệu:',
      for (final t in raw) '  + ${_buyLine(t)}',
      if (packaging.isNotEmpty) '- Vật tư:',
      for (final t in packaging) '  + ${_buyLine(t)}',
    ]);
  }

  if (parts.contains(SummaryPart.delivery)) {
    section('GIAO HÀNG', ['- Đã giao ${d.delivered}/${s.validOrders} đơn']);
  }

  if (parts.contains(SummaryPart.money)) {
    section('TIỀN', [
      '- Doanh thu: ${formatVnd(s.revenue)}',
      '- Đã thu: ${formatVnd(d.paid)}',
      '- Còn phải thu: ${formatVnd(d.due)}',
    ]);
  }

  if (parts.contains(SummaryPart.profit) && d.profit != null) {
    final t = d.profit!.total;
    section(d.status == BatchStatus.completed ? 'LỜI / LỖ' : 'LỜI / LỖ (tạm tính)', [
      '- ${_profitLine(t.profit)}',
      '- Tiền đi chợ: ${formatVnd(t.shopping)}',
      '- Chi phí khác: ${formatVnd(t.expenses)}',
    ]);
  }

  out
    ..add('')
    ..add('Tạo lúc: ${formatVnDateTime(nowUtc, today: today)}');
  return out.join('\n');
}

/// "tăng 12,5%" / "giảm 3%" so với tháng trước (null → không ghi).
String _change(double? p) =>
    p == null ? '' : ' (${p >= 0 ? 'tăng' : 'giảm'} ${formatVnNumber(p.abs(), maxDecimals: 1)}% so với tháng trước)';

/// Tin nhắn "Báo cáo tháng" ([report] tháng đang xem, [previous] tháng trước – để so sánh).
String monthReportText(MonthReport report, MonthReport previous, {required DateTime nowUtc, int topProducts = 5}) {
  final r = report;
  final hasPrev = !previous.isEmpty;
  final today = vnToday(nowUtc);
  final out = <String>[
    'BÁO CÁO ${r.month.label.toUpperCase()}'
        '${r.pendingCount > 0 ? ' (tạm tính: ${r.pendingCount} đợt chưa hoàn thành)' : ''}',
  ];
  if (r.isEmpty) {
    out.add('- Không có đợt nào trong tháng.');
  } else {
    out
      ..add(
        '- Doanh thu: ${formatVnd(r.revenue)}${_change(changePercent(r.revenue, previous.revenue, hasPrevious: hasPrev))}',
      )
      ..add('- ${_profitLine(r.profit)}${r.pendingCount > 0 ? ' (tạm tính: ${r.pendingCount} đợt chưa hoàn thành)' : ''}${_change(changePercent(r.profit, previous.profit, hasPrevious: hasPrev))}')
      ..add('- ${r.batches.length} đợt · ${r.orderCount} đơn hợp lệ · ${r.itemCount} bánh')
      ..add('- Đã thu: ${formatVnd(r.paid)} · Còn phải thu: ${formatVnd(r.due)}')
      ..add('')
      ..add('CÁC ĐỢT');
    for (final b in r.batches) {
      final p = b.profit.total.profit;
      out.add('- ${b.name}: ${p >= 0 ? 'lời' : 'lỗ'} ${formatVnd(p.abs())}${b.completed ? '' : ' (tạm tính)'}');
    }
    if (r.products.isNotEmpty) {
      out
        ..add('')
        ..add('BÁNH BÁN CHẠY');
      final top = r.products.take(topProducts).toList();
      for (var i = 0; i < top.length; i++) {
        out.add('${i + 1}. ${top[i].name}: ${top[i].count} bánh · ${formatVnd(top[i].revenue)}');
      }
    }
  }
  out
    ..add('')
    ..add('Tạo lúc: ${formatVnDateTime(nowUtc, today: today)}');
  return out.join('\n');
}
