// BÁO CÁO THÁNG (bước 6.1) – hàm thuần, không phụ thuộc giao diện / database.
// Dùng lại kết quả profit_calc (calculateBatchProfit) của TỪNG ĐỢT rồi cộng lại – KHÔNG tính lại.
//
// QUYẾT ĐỊNH ĐÃ CHỐT (CLAUDE.md 4.7):
// - Doanh thu và lời / lỗ tính THEO ĐỢT. Đợt thuộc tháng của NGÀY GIAO DỰ KIẾN; không có thì theo
//   ngày Hoàn thành (batches.completed_at, đổi sang giờ Việt Nam); chưa có cả hai → "Chưa xác định tháng".
// - Đợt chưa Hoàn thành vẫn tính (số "Tạm tính").
// - So với tháng trước: % thay đổi; tháng trước không có đợt nào → không so (null).

import '../utils/vietnamese_text.dart';
import '../utils/vn_date.dart';
import 'profit_calc.dart';

/// 1 tháng (năm + tháng).
class ReportMonth implements Comparable<ReportMonth> {
  const ReportMonth(this.year, this.month);

  /// Tháng chứa [date] (ngày theo lịch – không đổi múi giờ).
  factory ReportMonth.of(DateTime date) => ReportMonth(date.year, date.month);

  /// Tháng hiện tại theo giờ Việt Nam.
  factory ReportMonth.current([DateTime? utcNow]) => ReportMonth.of(vnNow(utcNow));

  final int year;
  final int month;

  ReportMonth get previous => month == 1 ? ReportMonth(year - 1, 12) : ReportMonth(year, month - 1);
  ReportMonth get next => month == 12 ? ReportMonth(year + 1, 1) : ReportMonth(year, month + 1);

  /// "Tháng 3/2026".
  String get label => 'Tháng $month/$year';

  /// "3/2026" (cột bảng).
  String get shortLabel => '$month/$year';

  @override
  int compareTo(ReportMonth other) => year != other.year ? year.compareTo(other.year) : month.compareTo(other.month);

  @override
  bool operator ==(Object other) => other is ReportMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => label;
}

/// Tháng của 1 đợt: theo ngày giao dự kiến [expectedDate] (ngày VN); không có thì theo thời điểm
/// Hoàn thành [completedAtUtc] đổi sang giờ Việt Nam (UTC+7); chưa có cả hai → null.
ReportMonth? monthOfBatch({DateTime? expectedDate, DateTime? completedAtUtc}) {
  if (expectedDate != null) return ReportMonth.of(expectedDate);
  if (completedAtUtc != null) return ReportMonth.of(vnNow(completedAtUtc));
  return null;
}

/// 1 đợt cho báo cáo: thông tin hiển thị + kết quả lời / lỗ + các đơn hợp lệ.
class ReportBatch {
  const ReportBatch({
    required this.id,
    required this.name,
    required this.completed,
    required this.month,
    required this.profit,
    required this.orders,
    this.sortDate,
  });

  final String id;
  final String name;
  final bool completed;

  /// null = "Chưa xác định tháng".
  final ReportMonth? month;
  final BatchProfit profit;

  /// Đơn HỢP LỆ của đợt (để đếm đơn / bánh, bánh bán chạy).
  final List<ProfitOrder> orders;

  /// Ngày dùng để sắp các đợt trong tháng (ngày giao dự kiến hoặc ngày Hoàn thành).
  final DateTime? sortDate;

  int get itemCount => orders.fold(0, (n, o) => n + o.lines.fold(0, (m, l) => m + l.quantity));
}

/// 1 dòng "bán chạy": bánh (số bánh) hoặc topping (số phần) + doanh thu.
class SellerRow {
  const SellerRow({required this.id, required this.name, required this.count, required this.revenue});
  final String id;
  final String name;
  final int count;
  final int revenue;
}

/// Báo cáo 1 tháng.
class MonthReport {
  const MonthReport({
    required this.month,
    required this.batches,
    required this.revenue,
    required this.profit,
    required this.paid,
    required this.due,
    required this.shopping,
    required this.expenses,
    required this.recipeCost,
    required this.orderCount,
    required this.itemCount,
    required this.products,
    required this.toppings,
    required this.missingPrice,
    required this.temporaryPrice,
    required this.recipeCostComplete,
  });

  final ReportMonth month;

  /// Các đợt trong tháng (sắp theo ngày rồi tên).
  final List<ReportBatch> batches;
  final int revenue;
  final int profit;
  final int paid;
  final int due;
  final int shopping;
  final int expenses;
  final int recipeCost;

  /// Hao hụt / dư = tiền đi chợ − giá vốn công thức (cộng các đợt).
  int get waste => shopping - recipeCost;

  final int orderCount;
  final int itemCount;

  /// Bánh bán chạy (số bánh nhiều → ít; doanh thu = giá bánh × số bánh, không kể topping).
  final List<SellerRow> products;

  /// Topping (số phần nhiều → ít; doanh thu = giá 1 phần × số phần).
  final List<SellerRow> toppings;

  /// Tên nguyên liệu "Chưa có giá" / dùng "giá tạm" trong các đợt của tháng (không trùng).
  final List<String> missingPrice;
  final List<String> temporaryPrice;

  /// false nếu có đợt thiếu giá nguyên liệu (giá vốn công thức chưa đủ).
  final bool recipeCostComplete;

  bool get isEmpty => batches.isEmpty;

  /// Số đợt chưa Hoàn thành (số liệu "Tạm tính").
  int get pendingCount => batches.where((b) => !b.completed).length;
}

/// Gộp các đợt [all] thuộc tháng [month] thành báo cáo.
MonthReport buildMonthReport(ReportMonth month, Iterable<ReportBatch> all) {
  final batches = all.where((b) => b.month == month).toList()
    ..sort((a, b) {
      final da = a.sortDate, db = b.sortDate;
      if (da != null && db != null && da != db) return da.compareTo(db);
      return compareVietnamese(a.name, b.name);
    });

  final productCount = <String, int>{};
  final productMoney = <String, int>{};
  final productName = <String, String>{};
  final toppingCount = <String, int>{};
  final toppingMoney = <String, int>{};
  final toppingName = <String, String>{};
  final missing = <String>{};
  final temporary = <String>{};
  var revenue = 0, profit = 0, paid = 0, due = 0, shopping = 0, expenses = 0, recipeCost = 0;
  var orderCount = 0, itemCount = 0;
  var complete = true;

  for (final b in batches) {
    final t = b.profit.total;
    revenue += t.revenue;
    profit += t.profit;
    shopping += t.shopping;
    expenses += t.expenses;
    paid += b.profit.paid;
    due += b.profit.due;
    recipeCost += b.profit.recipeCost;
    complete = complete && b.profit.recipeCostComplete;
    orderCount += b.orders.length;
    itemCount += b.itemCount;
    missing.addAll(b.profit.missingPrice.map((i) => i.name));
    temporary.addAll(b.profit.temporaryPrice.map((r) => r.ingredient.name));
    for (final o in b.orders) {
      for (final l in o.lines) {
        productCount[l.productId] = (productCount[l.productId] ?? 0) + l.quantity;
        productMoney[l.productId] = (productMoney[l.productId] ?? 0) + l.quantity * l.unitPrice;
        productName.putIfAbsent(l.productId, () => l.productName);
        for (final tp in l.toppings) {
          final portions = tp.portions * l.quantity;
          toppingCount[tp.toppingId] = (toppingCount[tp.toppingId] ?? 0) + portions;
          toppingMoney[tp.toppingId] = (toppingMoney[tp.toppingId] ?? 0) + portions * tp.unitPrice;
          toppingName.putIfAbsent(tp.toppingId, () => tp.name);
        }
      }
    }
  }

  List<SellerRow> rows(Map<String, int> count, Map<String, int> money, Map<String, String> name) =>
      [for (final id in count.keys) SellerRow(id: id, name: name[id]!, count: count[id]!, revenue: money[id]!)]
        ..sort((a, b) => a.count != b.count ? b.count.compareTo(a.count) : b.revenue.compareTo(a.revenue));

  return MonthReport(
    month: month,
    batches: batches,
    revenue: revenue,
    profit: profit,
    paid: paid,
    due: due,
    shopping: shopping,
    expenses: expenses,
    recipeCost: recipeCost,
    orderCount: orderCount,
    itemCount: itemCount,
    products: rows(productCount, productMoney, productName),
    toppings: rows(toppingCount, toppingMoney, toppingName),
    missingPrice: missing.toList()..sort(compareVietnamese),
    temporaryPrice: temporary.toList()..sort(compareVietnamese),
    recipeCostComplete: complete,
  );
}

/// % thay đổi so với tháng trước: (nay − trước) ÷ |trước| × 100. Tháng trước không có dữ liệu
/// ([hasPrevious] = false) hoặc bằng 0 → null (ẩn).
double? changePercent(int current, int previous, {required bool hasPrevious}) {
  if (!hasPrevious || previous == 0) return null;
  return (current - previous) * 100 / previous.abs();
}

/// 1 dòng của bảng "12 tháng gần nhất".
class MonthSummary {
  const MonthSummary({required this.month, required this.revenue, required this.profit, required this.batchCount});
  final ReportMonth month;
  final int revenue;
  final int profit;
  final int batchCount;
}

/// [count] tháng gần nhất tính tới [last] (mới nhất trước), kể cả tháng không có đợt nào.
List<MonthSummary> recentMonths(ReportMonth last, Iterable<ReportBatch> all, {int count = 12}) {
  final result = <MonthSummary>[];
  var m = last;
  for (var i = 0; i < count; i++) {
    final r = buildMonthReport(m, all);
    result.add(MonthSummary(month: m, revenue: r.revenue, profit: r.profit, batchCount: r.batches.length));
    m = m.previous;
  }
  return result;
}

/// Các đợt "Chưa xác định tháng" (không có ngày giao dự kiến, chưa Hoàn thành).
List<ReportBatch> undatedBatches(Iterable<ReportBatch> all) => all.where((b) => b.month == null).toList();
