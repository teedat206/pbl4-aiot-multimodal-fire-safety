import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_typography.dart';

class AppTheme {
  static ThemeData get darkTheme => ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.class1Notice,
          surface: AppColors.surface,
          error: AppColors.class4Emergency,
        ),
        textTheme: TextTheme(
          displayLarge: AppTypography.heading1,
          displayMedium: AppTypography.heading2,
          bodyLarge: AppTypography.body,
          bodyMedium: AppTypography.body,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
        ),
      );
}
