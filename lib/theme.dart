import 'package:material_ui/material_ui.dart';

const brown = Color(0xFF74574A);
const brownDark = Color(0xFF5F4337);
const sand = Color(0xFFF4EAD8);
const line = Color(0xFFE6DAC5);
const ink = Color(0xFF2E241F);
const ground = Color(0xFFFDF7EA);
const muted = Color(0xFF7A6D61);
const onBrownMuted = Color(0xFFE6D8CD);
const danger = Color(0xFFA12622);

/// Aksen terakota untuk tautan kecil seperti "Lihat semua".
const accent = Color(0xFFA8583A);

/// Krem lebih gelap untuk kartu sorotan.
const tint = Color(0xFFF1E3CF);

ThemeData appTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const buttonSize = Size.fromHeight(48);
  OutlineInputBorder field(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: color),
  );
  return ThemeData(
    fontFamily: 'Poppins',
    colorScheme: ColorScheme.fromSeed(seedColor: brown).copyWith(
      primary: brown,
      onPrimary: Colors.white,
      surface: ground,
      onSurface: ink,
    ),
    scaffoldBackgroundColor: ground,
    dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
    appBarTheme: const AppBarTheme(
      backgroundColor: ground,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        color: ink,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: shape, minimumSize: buttonSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: buttonSize,
        foregroundColor: brownDark,
        side: const BorderSide(color: line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: brown),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: ink,
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(brown),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
