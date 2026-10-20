// Số điện thoại Việt Nam.

/// Chuẩn hóa: chỉ giữ số, đổi đầu 84 (+84) thành 0. "+84 912.345.678" → "0912345678".
String normalizeVnPhone(String input) {
  var digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('84') && (digits.length == 11 || digits.length == 12)) {
    digits = '0${digits.substring(2)}';
  }
  return digits;
}

/// Kiểm tra số điện thoại VN: bắt đầu bằng 0, 10 số (di động) hoặc 11 số (máy bàn).
/// Trống thì hợp lệ (không bắt buộc). Trả về câu báo lỗi, hoặc null nếu hợp lệ.
String? validateVnPhone(String? input) {
  final phone = normalizeVnPhone(input ?? '');
  if (phone.isEmpty) return null;
  if (!phone.startsWith('0')) return 'Số điện thoại phải bắt đầu bằng số 0';
  if (phone.length != 10 && phone.length != 11) {
    return 'Số điện thoại phải có 10 số (máy bàn: 11 số)';
  }
  return null;
}

/// Dễ đọc: "0912345678" → "0912 345 678".
String formatVnPhone(String? phone) {
  if (phone == null || phone.isEmpty) return '';
  if (phone.length == 10) {
    return '${phone.substring(0, 4)} ${phone.substring(4, 7)} ${phone.substring(7)}';
  }
  if (phone.length == 11) {
    return '${phone.substring(0, 3)} ${phone.substring(3, 7)} ${phone.substring(7)}';
  }
  return phone;
}
