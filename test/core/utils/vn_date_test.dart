import 'package:bakery_erp/core/utils/vn_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('vnToday (giờ Việt Nam = UTC+7)', () {
    test('17:30 UTC đã sang ngày mới ở Việt Nam', () {
      expect(vnToday(DateTime.utc(2026, 10, 24, 17, 30)), DateTime(2026, 10, 25));
    });

    test('16:59 UTC vẫn là ngày cũ', () {
      expect(vnToday(DateTime.utc(2026, 10, 24, 16, 59)), DateTime(2026, 10, 24));
    });
  });

  group('dateKey / parseDateKey', () {
    test('ghi và đọc lại', () {
      expect(dateKey(DateTime(2026, 3, 5)), '2026-03-05');
      expect(parseDateKey('2026-03-05'), DateTime(2026, 3, 5));
    });

    test('bỏ phần giờ, sai dạng → null', () {
      expect(parseDateKey('2026-10-25T00:00:00Z'), DateTime(2026, 10, 25));
      expect(parseDateKey(null), isNull);
      expect(parseDateKey('25/10'), isNull);
      expect(parseDateKey('abcdefghijk'), isNull);
    });
  });

  test('isValidHhMm', () {
    for (final ok in ['00:00', '09:05', '14:30', '23:59']) {
      expect(isValidHhMm(ok), isTrue, reason: ok);
    }
    for (final bad in [null, '', '24:00', '9:05', '14:60', '14h30', '14:30:00']) {
      expect(isValidHhMm(bad), isFalse, reason: '$bad');
    }
    expect(hhmm(7, 5), '07:05');
  });

  group('formatDueDate', () {
    final today = DateTime(2026, 10, 20);

    test('có ngày + giờ', () {
      expect(formatDueDate(DateTime(2026, 10, 24), '14:30', today: today), 'Thứ Bảy, 24/10 – 14:30');
    });

    test('chỉ có ngày; Chủ Nhật', () {
      expect(formatDueDate(DateTime(2026, 10, 25), null, today: today), 'Chủ Nhật, 25/10');
    });

    test('khác năm thì thêm năm', () {
      expect(formatDueDate(DateTime(2027, 1, 4), '08:00', today: today), 'Thứ Hai, 04/01/2027 – 08:00');
    });

    test('không có ngày → null; giờ sai bị bỏ qua', () {
      expect(formatDueDate(null, '14:30', today: today), isNull);
      expect(formatDueDate(DateTime(2026, 10, 24), '25:00', today: today), 'Thứ Bảy, 24/10');
    });
  });

  group('thời điểm thanh toán (lưu UTC, hiện giờ Việt Nam)', () {
    test('giờ Việt Nam → UTC, qua nửa đêm', () {
      expect(vnToUtc(DateTime(2026, 11, 3), 10, 30), DateTime.utc(2026, 11, 3, 3, 30));
      expect(vnToUtc(DateTime(2026, 11, 3), 6, 0), DateTime.utc(2026, 11, 2, 23, 0));
    });

    test('đọc timestamptz nhiều dạng', () {
      expect(parseTimestamp('2026-11-03T03:30:00Z'), DateTime.utc(2026, 11, 3, 3, 30));
      expect(parseTimestamp('2026-11-03 03:30:00+00'), DateTime.utc(2026, 11, 3, 3, 30));
      expect(parseTimestamp('2026-11-03T10:30:00+07:00'), DateTime.utc(2026, 11, 3, 3, 30));
      expect(parseTimestamp(null), isNull);
      expect(parseTimestamp('xyz'), isNull);
    });

    test('hiển thị giờ Việt Nam', () {
      final today = DateTime(2026, 11, 1);
      expect(formatVnDateTime(DateTime.utc(2026, 11, 3, 3, 30), today: today), 'Thứ Ba, 03/11 – 10:30');
      expect(formatVnDateTime(DateTime.utc(2026, 11, 2, 23, 0), today: today), 'Thứ Ba, 03/11 – 06:00');
    });
  });
}
