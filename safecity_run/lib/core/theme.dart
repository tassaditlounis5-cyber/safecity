import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const navy = Color(0xFF26245E);
  static const ink = Color(0xFF2B2A52);
  static const muted = Color(0xFF8A89A8);
  static const blue = Color(0xFF0A62FF);
  static const coral = Color(0xFFF2476A);
  static const coralDark = Color(0xFFD92F5E);
  static const teal = Color(0xFF22C997);
  static const amber = Color(0xFFFFB020);
  static const purple = Color(0xFF7C5CF0);
  static const grey = Color(0xFF9A9AB5);

  static const gradTop = Color(0xFFD6DAF1);
  static const gradMid = Color(0xFFEEE3EE);
  static const gradBottom = Color(0xFFFBE6E8);
}

class AppTheme {
  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.coral,
        primary: AppColors.coral,
        surface: Colors.white,
      ),
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.gradMid,
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme).apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.navy,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
