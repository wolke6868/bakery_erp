import 'package:flutter/services.dart';

// Số kiểu Việt Nam: dấu chấm ngăn hàng nghìn, dấu phẩy là phần lẻ.
// Dùng chung cho số lượng (công thức, đi chợ), hệ số quy đổi và tiền.

/// Đọc số người dùng gõ. Nhận cả "0,5" và "0.5".
/// - Có dấu phẩy: phẩy là phần lẻ, chấm là ngăn nghìn ("1.234,5" → 1234.5).
/// - Chỉ có dấu chấm:
///   - nhiều dấu chấm → ngăn nghìn ("1.000.000" → 1000000);
///   - một dấu chấm và đúng 3 số phía sau, phần trước khác 0 → ngăn nghìn
///     ("25.000" → 25000, giống cách app hiển thị);
///   - còn lại → phần lẻ ("0.5" → 0.5, "1.25" → 1.25).
/// Trả về null nếu không phải số.
double? parseVnNumber(String? input) {
  var text = (input ?? '').replaceAll(RegExp(r'\s'), '');
  if (text.isEmpty) return null;
  if (!RegExp(r'^[0-9.,]+$').hasMatch(text)) return null;

  if (text.contains(',')) {
    if (','.allMatches(text).length > 1) return null;
    text = text.replaceAll('.', '').replaceAll(',', '.');
  } else {
    final dots = '.'.allMatches(text).length;
    if (dots > 1 || RegExp(r'^[1-9]\d{0,2}\.\d{3}$').hasMatch(text)) {
      text = text.replaceAll('.', '');
    }
  }
  return double.tryParse(text);
}

/// Hiển thị kiểu Việt Nam, tối đa [maxDecimals] số lẻ, bỏ số 0 thừa ở cuối.
/// 25000 → "25.000"; 0.5 → "0,5"; 1234.5678 → "1.234,568".
String formatVnNumber(num value, {int maxDecimals = 3}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(maxDecimals);
  final parts = fixed.split('.');
  final intPart = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  var decimals = parts.length > 1 ? parts[1].replaceFirst(RegExp(r'0+$'), '') : '';
  final result = decimals.isEmpty ? intPart : '$intPart,$decimals';
  return negative && result != '0' ? '-$result' : result;
}

/// Tiền VND: 25000 → "25.000 đ".
String formatVnd(int amount) => '${formatVnNumber(amount, maxDecimals: 0)} đ';

/// Số lẻ của một số (đếm sau khi đọc). 0.125 → 3.
int decimalPlaces(double value) {
  final text = formatVnNumber(value, maxDecimals: 10);
  final comma = text.indexOf(',');
  return comma < 0 ? 0 : text.length - comma - 1;
}

/// Kiểm tra ô số dương (số lượng, hệ số). Trả về câu báo lỗi hoặc null.
/// Server lưu numeric(12,3): tối đa 3 số lẻ, nhỏ hơn 1 tỷ.
String? validatePositiveNumber(String? input, {int maxDecimals = 3, bool required = true}) {
  final text = input?.trim() ?? '';
  if (text.isEmpty) return required ? 'Hãy nhập số' : null;
  final value = parseVnNumber(text);
  if (value == null) return 'Số không hợp lệ (ví dụ: 0,5 hoặc 1.000)';
  if (value <= 0) return 'Phải lớn hơn 0';
  if (value >= 1e9) return 'Số quá lớn';
  if (decimalPlaces(value) > maxDecimals) return 'Tối đa $maxDecimals số lẻ';
  return null;
}

/// Chỉ cho gõ số, dấu chấm và dấu phẩy.
final vnNumberInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
  LengthLimitingTextInputFormatter(16),
];

/// Bàn phím số có dấu phẩy/chấm trên điện thoại.
const vnNumberKeyboard = TextInputType.numberWithOptions(decimal: true);

// ---------------------------------------------------------------------------
// Tiền VND (số nguyên, không có phần lẻ).
// ---------------------------------------------------------------------------

/// Đọc số tiền: chỉ lấy chữ số ("150.000" → 150000). Trống → null.
int? parseVnd(String? input) {
  final digits = (input ?? '').replaceAll(RegExp(r'\D'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// Kiểm tra ô tiền: số nguyên ≥ 0.
String? validateVnd(String? input, {bool required = true}) {
  final value = parseVnd(input);
  if (value == null) return required ? 'Hãy nhập số tiền' : null;
  if (value >= 1000000000000) return 'Số tiền quá lớn';
  return null;
}

/// Ô tiền: chỉ nhận chữ số, tự thêm dấu chấm ngăn nghìn khi gõ ("150000" → "150.000").
class VndInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return TextEditingValue.empty;
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.length > 13) digits = digits.substring(0, 13);
    final text = formatVnNumber(int.parse(digits), maxDecimals: 0);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
