// Test GIỮ LẠI cho ô số dùng chung (lib/core/widgets/vn_number_field.dart).
// Mỗi lần "gõ" là bàn phím / bộ gõ gửi giá trị mới vào ô (giống trình duyệt gửi cho Flutter).
import 'package:bakery_erp/core/theme/app_theme.dart';
import 'package:bakery_erp/core/utils/vn_number.dart';
import 'package:bakery_erp/core/widgets/vn_number_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TextEditingController> pumpField(
  WidgetTester tester, {
  VnNumberKind kind = VnNumberKind.money,
  String initial = '',
  String? unit,
}) async {
  final controller = TextEditingController(text: initial);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Column(
        children: [
          VnNumberField(controller: controller, kind: kind, labelText: 'Ô số', unitLabel: unit),
          const TextField(key: Key('other')),
        ],
      ),
    ),
  ));
  return controller;
}

/// Bàn phím gửi giá trị mới [text] với con trỏ ở [caret] (mặc định cuối).
Future<void> type(WidgetTester tester, String text, {int? caret, TextRange composing = TextRange.empty}) async {
  tester.testTextInput.updateEditingValue(TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: caret ?? text.length),
    composing: composing,
  ));
  await tester.pump();
}

Future<void> leaveField(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('other')));
  await tester.pump();
}

void main() {
  testWidgets('gõ từng phím 3,5,0,0,0 → 35000; rời ô → 35.000; luôn có dòng "= 35.000 đ"', (tester) async {
    final c = await pumpField(tester);
    await tester.showKeyboard(find.byType(VnNumberField));
    var text = '';
    for (final key in ['3', '5', '0', '0', '0']) {
      text += key;
      await type(tester, text);
      expect(c.text, text, reason: 'đang gõ: ô giữ nguyên đúng những gì đã gõ');
    }
    expect(c.text, '35000');
    expect(find.text('= 35.000 đ'), findsOneWidget);
    await leaveField(tester);
    expect(c.text, '35.000');
    expect(parseVnd(c.text), 35000);
  });

  testWidgets('đúng tình huống lỗi: ô hiện "3.500", gõ thêm 0 ở cuối → 35.000 (không phải 335.000)', (tester) async {
    final c = await pumpField(tester, initial: '3.500');
    expect(c.text, '3.500');
    await tester.showKeyboard(find.byType(VnNumberField));
    await tester.pump();
    // Vào ô: đổi sang số thuần, con trỏ ở cuối.
    expect(c.text, '3500');
    expect(c.selection.baseOffset, 4);
    await type(tester, '35000');
    expect(c.text, '35000');
    await leaveField(tester);
    expect(c.text, '35.000');
  });

  testWidgets('gõ thêm / xóa số ở giữa: con trỏ không bị nhảy về cuối', (tester) async {
    final c = await pumpField(tester);
    await tester.showKeyboard(find.byType(VnNumberField));
    await type(tester, '35000');
    // Thêm "1" sau số 3 → 315000, con trỏ ngay sau số 1.
    await type(tester, '315000', caret: 2);
    expect(c.text, '315000');
    expect(c.selection.baseOffset, 2);
    // Xóa số 1 vừa thêm → 35000, con trỏ sau số 3.
    await type(tester, '35000', caret: 1);
    expect(c.text, '35000');
    expect(c.selection.baseOffset, 1);
    await leaveField(tester);
    expect(c.text, '35.000');
  });

  testWidgets('dán "35.000" vào ô tiền → 35000 khi đang gõ, 35.000 khi rời ô', (tester) async {
    final c = await pumpField(tester);
    await tester.showKeyboard(find.byType(VnNumberField));
    await type(tester, '35.000');
    expect(c.text, '35000'); // dấu chấm bị lọc, chỉ giữ số
    expect(find.text('= 35.000 đ'), findsOneWidget);
    await leaveField(tester);
    expect(c.text, '35.000');
  });

  testWidgets('bộ gõ đang gõ dở (gạch chân): ô KHÔNG tự sửa chữ, giữ nguyên vùng gõ dở', (tester) async {
    final c = await pumpField(tester, initial: '3.500');
    await tester.showKeyboard(find.byType(VnNumberField));
    await tester.pump();
    await type(tester, '35000', composing: const TextRange(start: 0, end: 5));
    expect(c.text, '35000');
    expect(c.value.composing, const TextRange(start: 0, end: 5));
  });

  testWidgets('ô số lẻ: nhận "0,5" và "0.5", hiện "= 0,5 g"; giá trị lớn hiện dấu chấm khi rời ô', (tester) async {
    final c = await pumpField(tester, kind: VnNumberKind.decimal, unit: 'g');
    await tester.showKeyboard(find.byType(VnNumberField));
    await type(tester, '0,5');
    expect(find.text('= 0,5 g'), findsOneWidget);
    await type(tester, '0.5');
    expect(c.text, '0.5');
    expect(find.text('= 0,5 g'), findsOneWidget);
    await type(tester, '25000,25');
    await leaveField(tester);
    expect(c.text, '25.000,25');
    expect(parseVnNumber(c.text), 25000.25);
    // Vào lại ô: số thuần, không có dấu chấm ngăn nghìn.
    await tester.showKeyboard(find.byType(VnNumberField));
    await tester.pump();
    expect(c.text, '25000,25');
  });

  test('dạng số thuần', () {
    expect(formatVnNumberRaw(35000), '35000');
    expect(formatVnNumberRaw(25000.5), '25000,5');
    expect(formatVnNumberRaw(0.125), '0,125');
    expect(formatVnNumberRaw(1000.0), '1000');
  });
}
