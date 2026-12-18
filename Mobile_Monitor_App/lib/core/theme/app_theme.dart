import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // Enterprise Light Control Room Surface Palette (Vercel / Linear / Datadog Light)
  static const Color pageBackground = Color(0xFFF8FAFC);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color subtleSurface = Color(0xFFF1F5F9);
  static const Color hoverSurface = Color(0xFFF8FAFC);
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderStrong = Color(0xFFCBD5E1);
  static const Color divider = Color(0xFFF1F5F9);
  static const Color tooltipBg = Color(0xFF0F172A);

  // Typography
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);

  // Accent / Series Colors
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color primaryBlueHover = Color(0xFF1D4ED8);
  static const Color tempColor = Color(0xFFC2410C);
  static const Color humidityColor = Color(0xFF2563EB);
  static const Color gasColor = Color(0xFF0F766E);
  static const Color riskColor = Color(0xFF7C3AED);
  static const Color statusSeriesColor = Color(0xFFA16207);

  // Connection Indicators
  static const Color onlineDot = Color(0xFF10B981);
  static const Color onlineText = Color(0xFF15803D);
  static const Color onlineBg = Color(0xFFECFDF5);
  static const Color waitingDot = Color(0xFFD97706);
  static const Color waitingText = Color(0xFF475569);
  static const Color waitingBg = Color(0xFFF8FAFC);
}

class AppRadius {
  static const double sm = 8.0;
  static const double md = 10.0;
  static const double card = 14.0;
  static const double modal = 16.0;
}

class AppShadows {
  /// 2-layer soft elevation shadow (opacity 3–5%) for Enterprise cards
  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0A0F172A), // ~4%
      blurRadius: 12,
      offset: Offset(0, 2),
    ),
    BoxShadow(
      color: Color(0x070F172A), // ~3%
      blurRadius: 20,
      offset: Offset(0, 6),
    ),
  ];

  /// Slightly lifted shadow on card hover
  static const List<BoxShadow> cardHover = [
    BoxShadow(
      color: Color(0x120F172A), // ~7%
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: Color(0x0A0F172A), // ~4%
      blurRadius: 26,
      offset: Offset(0, 10),
    ),
  ];

  /// Subtle micro shadow for interactive buttons on hover
  static const List<BoxShadow> buttonHover = [
    BoxShadow(
      color: Color(0x0F0F172A),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  /// Deep crisp elevation for frosted dialogs
  static const List<BoxShadow> modal = [
    BoxShadow(
      color: Color(0x240F172A),
      blurRadius: 40,
      offset: Offset(0, 20),
    ),
    BoxShadow(
      color: Color(0x120F172A),
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ];
}

class AppTextStyles {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];
}

class RiskTierInfo {
  final int level;
  final String code;
  final String shortName;
  final String shortDesc;
  final String bannerTitle;
  final String badgeLabel;
  final Color textColor;
  final Color accentColor;
  final Color bgColor;
  final Color borderColor;
  final IconData icon;

  const RiskTierInfo({
    required this.level,
    required this.code,
    required this.shortName,
    required this.shortDesc,
    required this.bannerTitle,
    required this.badgeLabel,
    required this.textColor,
    required this.accentColor,
    required this.bgColor,
    required this.borderColor,
    required this.icon,
  });

  static const List<RiskTierInfo> allTiers = [
    RiskTierInfo(
      level: 0,
      code: 'T0',
      shortName: 'An toàn',
      shortDesc: 'Ổn định',
      bannerTitle: 'Môi trường an toàn',
      badgeLabel: 'T0 · An toàn',
      textColor: Color(0xFF15803D),
      accentColor: Color(0xFF16A34A),
      bgColor: Color(0xFFF0FDF4),
      borderColor: Color(0xFF86EFAC),
      icon: Icons.verified_user_outlined,
    ),
    RiskTierInfo(
      level: 1,
      code: 'T1',
      shortName: 'Nhiệt cao',
      shortDesc: '≥40°C',
      bannerTitle: 'Nhiệt cao bất thường',
      badgeLabel: 'T1 · Nhiệt cao (≥40°C)',
      textColor: Color(0xFFB45309),
      accentColor: Color(0xFFD97706),
      bgColor: Color(0xFFFFFBEB),
      borderColor: Color(0xFFFCD34D),
      icon: Icons.warning_amber_rounded,
    ),
    RiskTierInfo(
      level: 2,
      code: 'T2',
      shortName: 'Cảnh báo sớm',
      shortDesc: 'Khí/khói',
      bannerTitle: 'Cảnh báo sớm khí/khói',
      badgeLabel: 'T2 · Cảnh báo sớm',
      textColor: Color(0xFFC2410C),
      accentColor: Color(0xFFEA580C),
      bgColor: Color(0xFFFFF7ED),
      borderColor: Color(0xFFFDBA74),
      icon: Icons.cloud_outlined,
    ),
    RiskTierInfo(
      level: 3,
      code: 'T3',
      shortName: 'Nguy hiểm',
      shortDesc: 'Vượt ngưỡng',
      bannerTitle: 'Nguy hiểm — Vượt ngưỡng',
      badgeLabel: 'T3 · Nguy hiểm',
      textColor: Color(0xFFDC2626),
      accentColor: Color(0xFFEF4444),
      bgColor: Color(0xFFFEF2F2),
      borderColor: Color(0xFFFCA5A5),
      icon: Icons.error_outline_rounded,
    ),
    RiskTierInfo(
      level: 4,
      code: 'T4',
      shortName: 'Báo động cháy',
      shortDesc: 'Lửa/khói',
      bannerTitle: 'Báo động cháy khẩn cấp!',
      badgeLabel: 'T4 · Báo động cháy',
      textColor: Color(0xFF991B1B),
      accentColor: Color(0xFFDC2626),
      bgColor: Color(0xFFFEE2E2),
      borderColor: Color(0xFFEF4444),
      icon: Icons.local_fire_department_rounded,
    ),
  ];

  static RiskTierInfo fromLevel(int level) {
    final clamped = level.clamp(0, 4);
    return allTiers[clamped];
  }
}

class AppTheme {
  static ThemeData get lightTheme {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.pageBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryBlue,
        brightness: Brightness.light,
        surface: AppColors.cardBackground,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(const Color(0xFFCBD5E1)),
        radius: const Radius.circular(6),
        thickness: WidgetStateProperty.all(5),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardBackground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dividerColor: AppColors.border,
    );
  }
}
