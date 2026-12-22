// Test GIỮ LẠI: tin nhắn tổng kết nội bộ (bước 6.2) – so khớp NGUYÊN VĂN: tổng kết đợt (đủ 6 phần,
// phần tick sẵn theo trạng thái, chưa ghi lượt nấu / đã mua đủ) và báo cáo tháng. Không emoji.
import 'package:bakery_erp/core/calc/batch_calc.dart';
import 'package:bakery_erp/core/calc/cooking_calc.dart';
import 'package:bakery_erp/core/calc/profit_calc.dart';
import 'package:bakery_erp/core/calc/recipe_calc.dart';
import 'package:bakery_erp/core/calc/report_calc.dart';
import 'package:bakery_erp/core/share/summary_texts.dart';
import 'package:flutter_test/flutter_test.dart';

const nep = CalcIngredient(
  id: 'nep',
  name: 'Gạo nếp',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
  isPinned: true,
);
const muoi = CalcIngredient(
  id: 'muoi',
  name: 'Muối',
  kind: IngredientKind.raw,
  baseUnit: 'g',
  purchaseUnit: 'kg',
  purchaseFactor: 1000,
);
const la = CalcIngredient(
  id: 'la',
  name: 'Lá chuối',
  kind: IngredientKind.packaging,
  baseUnit: 'lá',
  purchaseUnit: 'bó',
  purchaseFactor: 50,
);

BatchLineInput line(String id, String name, int qty, int price, {List<BatchToppingInput> toppings = const []}) =>
    BatchLineInput(productId: id, name: name, quantity: qty, unitPrice: price, toppings: toppings);

/// BatchProfit chỉ có số tổng (đủ cho tin nhắn).
BatchProfit profitOf(
  ProfitColumn main, {
  ProfitColumn late = const ProfitColumn(revenue: 0, shopping: 0, expenses: 0),
  int paid = 0,
  int due = 0,
}) => BatchProfit(
  main: main,
  late: late,
  paid: paid,
  due: due,
  recipeCost: 0,
  recipeCostComplete: true,
  ingredients: const [],
  products: const [],
  toppings: const [],
  missingPrice: const [],
  temporaryPrice: const [],
  productsWithoutRecipe: const [],
  issues: const [],
  hasLate: late.revenue > 0,
);

final now = DateTime.utc(2026, 11, 3, 9, 30); // 16:30 Thứ Ba 03/11 giờ VN

void main() {
  final summary = summarizeBatch([
    BatchOrderInput(statusCode: 'new', isLateAddition: false, lines: [line('tet', 'Bánh tét nhân đậu', 90, 150000)]),
    BatchOrderInput(
      statusCode: 'awaiting_delivery',
      isLateAddition: true,
      lines: [line('tet', 'Bánh tét nhân đậu', 10, 150000)],
    ),
    BatchOrderInput(
      statusCode: 'delivered',
      isLateAddition: false,
      lines: [
        line(
          'u',
          'Bánh ú',
          20,
          20000,
          toppings: const [
            BatchToppingInput(toppingId: 'trung', name: 'Trứng muối', unitPrice: 10000, portionsPerItem: 1),
          ],
        ),
      ],
    ),
    BatchOrderInput(statusCode: 'cancelled', isLateAddition: false, lines: [line('tet', 'Bánh tét nhân đậu', 50, 1)]),
  ]);

  test('nấu bánh: đã nấu đủ / dư thì không dùng dấu ~', () {
    String cookingText(Map<String, int> cooked) => batchSummaryText(
      BatchSummaryData(
        name: 'Đợt Tết',
        status: BatchStatus.cooking,
        summary: summary,
        cookingRows: cookingRows(summary.products, cooked),
        hasCookingRounds: true,
        toBuy: const [],
      ),
      {SummaryPart.cooking},
      nowUtc: now,
    );
    expect(cookingText({'tet': 100, 'u': 20}), contains('NẤU BÁNH\n- Đã nấu đủ 120 bánh\n'));
    expect(cookingText({'tet': 105, 'u': 20}), contains('NẤU BÁNH\n- Đã nấu 125 bánh (dư 5)\n'));
    expect(cookingText({'tet': 105, 'u': 20}), isNot(contains('~')));
  });

  test('tổng kết đợt: đủ 6 phần, nguyên văn', () {
    final data = BatchSummaryData(
      name: 'Đợt Tết',
      status: BatchStatus.cooking,
      expectedDate: DateTime(2026, 11, 7),
      summary: summary,
      cookingRows: cookingRows(summary.products, {'tet': 80, 'u': 20}),
      hasCookingRounds: true,
      toBuy: const [MaterialTotal(la, 130), MaterialTotal(muoi, 300), MaterialTotal(nep, 50200)],
      delivered: 1,
      paid: 5000000,
      due: 10600000,
      profit: profitOf(
        const ProfitColumn(revenue: 14100000, shopping: 2169000, expenses: 900000),
        late: const ProfitColumn(revenue: 1500000, shopping: 241000, expenses: 100000),
      ),
    );
    expect(batchSummaryText(data, SummaryPart.values.toSet(), nowUtc: now), '''
TỔNG KẾT ĐỢT: Đợt Tết (Nấu bánh)
Ngày giao dự kiến: Thứ Bảy, 07/11

ĐƠN HÀNG
- 3 đơn hợp lệ · 120 bánh
- Bánh tét nhân đậu: 100 (đặt thêm 10)
- Bánh ú: 20
- Topping:
  + Trứng muối: 20 phần

NẤU BÁNH
- Đã nấu ~100/120 bánh
- Còn thiếu:
  + Bánh tét nhân đậu: 20

CẦN MUA
- Nguyên liệu:
  + Gạo nếp: 51 kg
  + Muối: 1 kg
- Vật tư:
  + Lá chuối: 3 bó

GIAO HÀNG
- Đã giao 1/3 đơn

TIỀN
- Doanh thu: 15.600.000 đ
- Đã thu: 5.000.000 đ
- Còn phải thu: 10.600.000 đ

LỜI / LỖ (tạm tính)
- Lời: 12.190.000 đ
- Tiền đi chợ: 2.410.000 đ
- Chi phí khác: 1.000.000 đ

Tạo lúc: Thứ Ba, 03/11 – 16:30''');
  });

  test('chưa ghi lượt nấu / đã mua đủ / đợt Hoàn thành (lỗ, không "tạm tính"); không ngày giao', () {
    final data = BatchSummaryData(
      name: 'Đợt Rằm',
      status: BatchStatus.completed,
      summary: summary,
      cookingRows: cookingRows(summary.products, const {}),
      toBuy: const [],
      profit: profitOf(const ProfitColumn(revenue: 1000000, shopping: 1200000, expenses: 50000)),
    );
    expect(batchSummaryText(data, {SummaryPart.cooking, SummaryPart.shopping, SummaryPart.profit}, nowUtc: now), '''
TỔNG KẾT ĐỢT: Đợt Rằm (Hoàn thành)

NẤU BÁNH
- Chưa ghi số đã nấu

CẦN MUA
- Đã mua đủ

LỜI / LỖ
- Lỗ: 250.000 đ
- Tiền đi chợ: 1.200.000 đ
- Chi phí khác: 50.000 đ

Tạo lúc: Thứ Ba, 03/11 – 16:30''');
  });

  test('phần tick sẵn theo trạng thái + lưu / đọc lựa chọn', () {
    String nos(BatchStatus s) => encodeSummaryParts(defaultSummaryParts(s));
    expect(nos(BatchStatus.collecting), '1,3,5');
    expect(nos(BatchStatus.cooking), '1,2,3,5');
    expect(nos(BatchStatus.delivering), '1,4,5');
    expect(nos(BatchStatus.completed), '1,5,6');
    expect(decodeSummaryParts('6, 2,x'), {SummaryPart.cooking, SummaryPart.profit});
    expect(decodeSummaryParts(null), isNull);
  });

  test('báo cáo tháng: nguyên văn', () {
    ProfitLine tet(int q) => ProfitLine(productId: 'tet', productName: 'Bánh tét', unitPrice: 150000, quantity: q);
    ProfitLine u(int q) => ProfitLine(productId: 'u', productName: 'Bánh ú', unitPrice: 20000, quantity: q);
    const feb = ReportMonth(2026, 2);
    final batches = [
      ReportBatch(
        id: 'A',
        name: 'Đợt A',
        completed: true,
        month: feb,
        sortDate: DateTime(2026, 2, 10),
        orders: [
          ProfitOrder(isLate: false, lines: [tet(10), u(20)]),
        ],
        profit: profitOf(
          const ProfitColumn(revenue: 1900000, shopping: 200000, expenses: 100000),
          paid: 1000000,
          due: 900000,
        ),
      ),
      ReportBatch(
        id: 'B',
        name: 'Đợt B',
        completed: false,
        month: feb,
        sortDate: DateTime(2026, 2, 1),
        orders: [
          ProfitOrder(isLate: false, lines: [tet(5)]),
        ],
        profit: profitOf(const ProfitColumn(revenue: 750000, shopping: 0, expenses: 0), due: 750000),
      ),
      ReportBatch(
        id: 'D',
        name: 'Đợt D',
        completed: true,
        month: const ReportMonth(2026, 1),
        orders: [
          ProfitOrder(isLate: false, lines: [tet(6)]),
        ],
        profit: profitOf(const ProfitColumn(revenue: 900000, shopping: 0, expenses: 0)),
      ),
    ];
    final text = monthReportText(buildMonthReport(feb, batches), buildMonthReport(feb.previous, batches), nowUtc: now);
    expect(text, '''
BÁO CÁO THÁNG 2/2026 (tạm tính: 1 đợt chưa hoàn thành)
- Doanh thu: 2.650.000 đ (tăng 194,4% so với tháng trước)
- Lời: 2.350.000 đ (tạm tính: 1 đợt chưa hoàn thành) (tăng 161,1% so với tháng trước)
- 2 đợt · 2 đơn hợp lệ · 35 bánh
- Đã thu: 1.000.000 đ · Còn phải thu: 1.650.000 đ

CÁC ĐỢT
- Đợt B: lời 750.000 đ (tạm tính)
- Đợt A: lời 1.600.000 đ

BÁNH BÁN CHẠY
1. Bánh ú: 20 bánh · 400.000 đ
2. Bánh tét: 15 bánh · 2.250.000 đ

Tạo lúc: Thứ Ba, 03/11 – 16:30''');

    // Tháng trống; tháng 1 không có tháng trước → không so sánh.
    expect(
      monthReportText(
        buildMonthReport(const ReportMonth(2026, 3), batches),
        buildMonthReport(feb, batches),
        nowUtc: now,
      ),
      'BÁO CÁO THÁNG 3/2026\n- Không có đợt nào trong tháng.\n\nTạo lúc: Thứ Ba, 03/11 – 16:30',
    );
    final jan = monthReportText(
      buildMonthReport(const ReportMonth(2026, 1), batches),
      buildMonthReport(const ReportMonth(2025, 12), batches),
      nowUtc: now,
    );
    expect(jan, contains('- Doanh thu: 900.000 đ\n'));
    expect(jan, isNot(contains('so với tháng trước')));
  });

  test('không có emoji trong tin nhắn', () {
    final emoji = RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true);
    final data = BatchSummaryData(name: 'Đợt', status: BatchStatus.collecting, summary: summary, toBuy: const []);
    expect(emoji.hasMatch(batchSummaryText(data, SummaryPart.values.toSet(), nowUtc: now)), isFalse);
  });
}
