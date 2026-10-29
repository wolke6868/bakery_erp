import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/vn_date.dart';

/// Chữ tiếng Việt cho BỘ CHỌN NGÀY / GIỜ (lịch tuần bắt đầu Thứ Hai, ngày dạng dd/MM/yyyy).
/// Chỉ áp dụng quanh bộ chọn (xem [showVnDatePicker], [showVnTimePicker]) nên không cần cài
/// thêm package flutter_localizations.
class ViPickerLocalizations extends DefaultMaterialLocalizations {
  const ViPickerLocalizations();

  static const delegate = _ViPickerLocalizationsDelegate();

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  int get firstDayOfWeekIndex => 1; // Thứ Hai

  /// Thứ tự BẮT BUỘC bắt đầu từ Chủ Nhật (Flutter tự xoay theo firstDayOfWeekIndex).
  @override
  List<String> get narrowWeekdays => const ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];

  @override
  String formatMonthYear(DateTime date) => 'Tháng ${date.month}, ${date.year}';

  @override
  String formatMediumDate(DateTime date) => '${vnWeekdayName(date)}, ${_two(date.day)}/${_two(date.month)}';

  @override
  String formatFullDate(DateTime date) =>
      '${vnWeekdayName(date)}, ${_two(date.day)}/${_two(date.month)}/${date.year}';

  @override
  String formatShortDate(DateTime date) => '${_two(date.day)}/${_two(date.month)}/${date.year}';

  @override
  String formatShortMonthDay(DateTime date) => '${_two(date.day)}/${_two(date.month)}';

  @override
  String formatCompactDate(DateTime date) => '${_two(date.day)}/${_two(date.month)}/${date.year}';

  /// Ô nhập ngày bằng tay: dd/MM/yyyy.
  @override
  DateTime? parseCompactDate(String? inputString) {
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(inputString?.trim() ?? '');
    if (m == null) return null;
    final day = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final year = int.parse(m.group(3)!);
    final date = DateTime(year, month, day);
    if (date.day != day || date.month != month) return null; // ví dụ 31/02
    return date;
  }

  @override
  String get dateHelpText => 'dd/mm/yyyy';
  @override
  String get datePickerHelpText => 'Chọn ngày';
  @override
  String get dateInputLabel => 'Nhập ngày';
  @override
  String get invalidDateFormatLabel => 'Sai định dạng (dd/mm/yyyy)';
  @override
  String get dateOutOfRangeLabel => 'Ngoài khoảng cho phép';
  @override
  String get calendarModeButtonLabel => 'Chuyển sang lịch';
  @override
  String get inputDateModeButtonLabel => 'Chuyển sang nhập ngày';
  @override
  String get previousMonthTooltip => 'Tháng trước';
  @override
  String get nextMonthTooltip => 'Tháng sau';
  @override
  String get selectYearSemanticsLabel => 'Chọn năm';
  @override
  String get okButtonLabel => 'Chọn';
  @override
  String get cancelButtonLabel => 'Hủy';

  @override
  String get timePickerDialHelpText => 'Chọn giờ';
  @override
  String get timePickerInputHelpText => 'Nhập giờ';
  @override
  String get timePickerHourLabel => 'Giờ';
  @override
  String get timePickerMinuteLabel => 'Phút';
  @override
  String get invalidTimeLabel => 'Giờ không hợp lệ';
  @override
  String get dialModeButtonLabel => 'Chuyển sang mặt đồng hồ';
  @override
  String get inputTimeModeButtonLabel => 'Chuyển sang nhập giờ';
}

class _ViPickerLocalizationsDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _ViPickerLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(const ViPickerLocalizations());

  @override
  bool shouldReload(_ViPickerLocalizationsDelegate old) => false;
}

Widget _vi(BuildContext context, Widget? child) => Localizations.override(
      context: context,
      delegates: const [ViPickerLocalizations.delegate],
      child: child,
    );

/// Bộ chọn ngày tiếng Việt, tuần bắt đầu Thứ Hai.
Future<DateTime?> showVnDatePicker(
  BuildContext context, {
  DateTime? initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) =>
    showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
      builder: _vi,
    );

/// Bộ chọn giờ 24h tiếng Việt.
Future<TimeOfDay?> showVnTimePicker(BuildContext context, {required TimeOfDay initialTime, String? helpText}) =>
    showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: helpText,
      builder: (context, child) => _vi(
        context,
        MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      ),
    );
