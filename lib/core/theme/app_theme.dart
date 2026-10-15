import 'package:flutter/material.dart';

/// Giao diện dùng chung cho cả app: tông nâu ấm kiểu tiệm bánh, font Inter,
/// nút và ô nhập to để dễ bấm trên điện thoại.
class AppTheme {
  AppTheme._();

  /// Nâu bánh nướng.
  static const Color brandBrown = Color(0xFF8B5A2B);

  /// Nền kem nhạt.
  static const Color creamBackground = Color(0xFFFFF8F0);

  static const double _radius = 12;

  /// Chỉ đặt chiều CAO tối thiểu 52. KHÔNG ép rộng vô hạn (Size.fromHeight) vì nút
  /// nằm trong Row / hộp thoại sẽ lỗi bố cục. Cần nút rộng hết màn thì bọc
  /// SizedBox(width: double.infinity) ở màn đó.
  static const Size _buttonSize = Size(64, 52);
  static const TextStyle _buttonText = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

  static ThemeData get light {
    final colors = ColorScheme.fromSeed(
      seedColor: brandBrown,
      primary: brandBrown,
      surface: creamBackground,
    );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius));

    return ThemeData(
      colorScheme: colors,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: creamBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: creamBackground,
        foregroundColor: colors.onSurface,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: _buttonSize, shape: shape, textStyle: _buttonText),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: _buttonSize, shape: shape, textStyle: _buttonText),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: _buttonText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(_radius)),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
