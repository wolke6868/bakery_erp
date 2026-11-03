// Ngày giờ kiểu Việt Nam (giờ Việt Nam = UTC+7, không đổi giờ mùa hè).

/// Tên thứ theo DateTime.weekday (1 = Thứ Hai … 7 = Chủ Nhật).
const vnWeekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];

String vnWeekdayName(DateTime date) => vnWeekdays[date.weekday - 1];

/// Bây giờ theo giờ Việt Nam (dùng cho mã đơn, "Hôm nay", "Ngày mai").
DateTime vnNow([DateTime? utcNow]) => (utcNow ?? DateTime.now()).toUtc().add(const Duration(hours: 7));

/// Hôm nay theo giờ Việt Nam (chỉ ngày).
DateTime vnToday([DateTime? utcNow]) {
  final n = vnNow(utcNow);
  return DateTime(n.year, n.month, n.day);
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Lưu database: "2026-10-25".
String dateKey(DateTime date) => '${date.year}-${_two(date.month)}-${_two(date.day)}';

/// Đọc "2026-10-25" (bỏ phần giờ nếu có). Sai dạng → null.
DateTime? parseDateKey(String? value) {
  if (value == null || value.length < 10) return null;
  final d = DateTime.tryParse(value.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Giờ "HH:mm" hợp lệ (00:00 – 23:59)?
bool isValidHhMm(String? value) =>
    value != null && RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(value);

/// "14:30" từ giờ + phút.
String hhmm(int hour, int minute) => '${_two(hour)}:${_two(minute)}';

/// "Thứ Bảy, 25/10" (+ "/2027" nếu khác năm hiện tại) + " – 14:30" nếu có giờ.
/// Không có ngày → null.
String? formatDueDate(DateTime? date, String? time, {DateTime? today}) {
  if (date == null) return null;
  final year = (today ?? vnToday()).year;
  final day = '${_two(date.day)}/${_two(date.month)}${date.year == year ? '' : '/${date.year}'}';
  final timePart = isValidHhMm(time) ? ' – $time' : '';
  return '${vnWeekdayName(date)}, $day$timePart';
}

/// Thời điểm (UTC) của ngày [date] lúc [hour]:[minute] GIỜ VIỆT NAM – để lưu timestamptz.
DateTime vnToUtc(DateTime date, int hour, int minute) =>
    DateTime.utc(date.year, date.month, date.day, hour, minute).subtract(const Duration(hours: 7));

/// Đọc timestamptz từ database ("2026-11-03T03:30:00Z", "2026-11-03 03:30:00+00"…) → UTC. Sai → null.
DateTime? parseTimestamp(String? value) => value == null ? null : DateTime.tryParse(value)?.toUtc();

/// "Thứ Hai, 03/11 – 10:30" theo giờ Việt Nam từ 1 thời điểm UTC (thêm /năm nếu khác năm nay).
String formatVnDateTime(DateTime utc, {DateTime? today}) {
  final vn = vnNow(utc);
  return formatDueDate(DateTime(vn.year, vn.month, vn.day), hhmm(vn.hour, vn.minute), today: today)!;
}
