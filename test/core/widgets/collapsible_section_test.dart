// Test GIỮ LẠI: nút khung thu gọn dùng chung (CollapsibleSection / CollapsibleHeader) – cao ≥ 48px,
// cả khung bấm được, mũi tên xoay, nội dung chỉ hiện khi mở, không tràn ở 390px chữ 130%.
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/core/widgets/collapsible_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpPhone(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(1.3)),
        child: Scaffold(
          body: ListView(padding: const EdgeInsets.all(16), children: [child]),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('mặc định thu gọn; bấm bất kỳ chỗ nào trên khung để mở / đóng; mũi tên xoay', (tester) async {
    await pumpPhone(
      tester,
      const CollapsibleSection(
        icon: Icons.soup_kitchen_outlined,
        title: 'Cần chuẩn bị (bán thành phẩm) – tên rất dài để thử xuống dòng ở màn hình nhỏ',
        count: 12,
        children: [Text('Nội dung bên trong')],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Nội dung bên trong'), findsNothing);

    final header = find.byType(CollapsibleHeader);
    expect(tester.getSize(header).height, greaterThanOrEqualTo(48));
    expect(tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns, 0);

    // Bấm vào mép trái khung (không phải mũi tên) vẫn mở.
    await tester.tapAt(tester.getTopLeft(header) + const Offset(6, 6));
    await tester.pumpAndSettle();
    expect(find.text('Nội dung bên trong'), findsOneWidget);
    expect(tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns, 0.5);

    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.text('Nội dung bên trong'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiêu đề tùy biến + nền riêng (nhóm đợt) – không tràn', (tester) async {
    var open = false;
    await pumpPhone(
      tester,
      StatefulBuilder(
        builder: (context, setState) => CollapsibleHeader(
          icon: Icons.bakery_dining,
          background: Colors.blue.shade100,
          expanded: open,
          onTap: () => setState(() => open = !open),
          titleWidget: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Đợt Tết 2027 – đợt 1 giao trước 28 tháng Chạp'),
              Text('12 đơn · 340 bánh · 51.000.000 đ · còn 12.500.000 đ'),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final material = tester.widget<Material>(
      find.descendant(of: find.byType(CollapsibleHeader), matching: find.byType(Material)).first,
    );
    expect(material.color, Colors.blue.shade100);
    await tester.tap(find.byType(CollapsibleHeader));
    await tester.pumpAndSettle();
    expect(open, isTrue);
  });
}
