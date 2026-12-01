import 'package:flutter/material.dart';
import 'page_session.dart';

final ValueNotifier<bool> darkMode = ValueNotifier(
  readPreference('thaqwa.dark_mode') == 'true',
);

void setDarkMode(bool value) {
  darkMode.value = value;
  writePreference('thaqwa.dark_mode', '$value');
}

class AppColors {
  static const dark = Color(0xFF342A24);
  static const green = Color(0xFF633B2B);
  static const brightGreen = Color(0xFFA66A43);
  static const paleGreen = Color(0xFFF2EAE2);
  static const text = Color(0xFF342A24);
  static const muted = Color(0xFF786B61);
  static const line = Color(0xFFE7DFD5);
}

class AppTheme {
  static ThemeData dark() {
    const surface = Color(0xFF302722);
    const foreground = Color(0xFFF7EAE0);
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFD4A37B),
        brightness: Brightness.dark,
        surface: surface,
      ),
      scaffoldBackgroundColor: const Color(0xFF1E1916),
      textTheme: light().textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: foreground,
      ),
      cardColor: surface,
      dividerColor: const Color(0xFF55453B),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFA66A43),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          minimumSize: const Size.fromHeight(46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          side: const BorderSide(color: Color(0xFF786255)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          minimumSize: const Size.fromHeight(46),
        ),
      ),
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      textTheme: ThemeData.light().textTheme
          .apply(fontFamily: 'Inter')
          .copyWith(
            headlineLarge: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
            headlineMedium: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
            headlineSmall: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
            titleLarge: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
            titleMedium: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.green),
      scaffoldBackgroundColor: const Color(0xFFF7F4EF),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          minimumSize: const Size.fromHeight(46),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.green,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          side: const BorderSide(color: AppColors.line),
          minimumSize: const Size.fromHeight(46),
        ),
      ),
    );
  }
}
