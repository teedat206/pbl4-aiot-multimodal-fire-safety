import 'package:flutter/material.dart';
import '../../theme/app_typography.dart';

/// Semantic & Accent constants — chỉ dùng màu rực ở trạng thái, ngưỡng & chuỗi dữ liệu
class AppColors {
  // Semantic Fire Safety Tiers (T0–T4)
  static const Color tier0Safe = Color(0xFF10B981);
  static const Color tier1Heat = Color(0xFFF59E0B);
  static const Color tier2Early = Color(0xFFF97316);
  static const Color tier3Danger = Color(0xFFEF4444);
  static const Color tier4Alarm = Color(0xFFDC2626);

  // Executive Accent & Chart Series Colors
  static const Color primaryBlue = Color(0xFF3B82F6);
  static const Color primaryBlueHover = Color(0xFF2563EB);
  static const Color tempColor = Color(0xFFF97316);
  static const Color humidityColor = Color(0xFF38BDF8);
  static const Color gasColor = Color(0xFF14B8A6);
  static const Color statusSeriesColor = Color(0xFFF59E0B);

  // Status Dots
  static const Color onlineDot = Color(0xFF10B981);
  static const Color onlineText = Color(0xFF10B981);
  static const Color waitingDot = Color(0xFFF59E0B);
  static const Color offlineDot = Color(0xFFEF4444);
}

class AppRadius {
  static const double sm = 8.0;
  static const double md = 10.0;
  static const double card = 14.0;
  static const double modal = 16.0;
}

/// Wrapper gọn trỏ về [AppTypography] (Be Vietnam Pro + JetBrains Mono).
class AppTextStyles {
  static const List<FontFeature> tabular = AppTypography.tabular;

  /// CHỈ dùng cho timestamp/đồng hồ, mã thiết bị, nhãn kỹ thuật Zone Radar, URL/endpoint & mã T0–T4 độc lập.
  static TextStyle mono({
    double fontSize = 11.5,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      AppTypography.mono(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  /// `Be Vietnam Pro` cho tiếng Việt, tiêu đề, nhãn, trạng thái & badge.
  static TextStyle sans({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
    bool tabularFigures = false,
  }) =>
      AppTypography.sans(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        tabularFigures: tabularFigures,
      );

  /// `Be Vietnam Pro` + `tabularFigures` cho số đo lớn, Arc Gauge, Min/Max, Rate-of-Rise, số đếm.
  static TextStyle numeric({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      AppTypography.numeric(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static TextStyle pageTitle({Color? color, double fontSize = 16}) =>
      AppTypography.pageTitle(color: color, fontSize: fontSize);

  static TextStyle cardTitle({Color? color, double fontSize = 13.5}) =>
      AppTypography.cardTitle(color: color, fontSize: fontSize);

  static TextStyle modalTitle({Color? color, double fontSize = 16}) =>
      AppTypography.modalTitle(color: color, fontSize: fontSize);

  static TextStyle subtitle({
    Color? color,
    double fontSize = 11.5,
    bool tabularFigures = false,
  }) =>
      AppTypography.subtitle(
        color: color,
        fontSize: fontSize,
        tabularFigures: tabularFigures,
      );

  static TextStyle metricValue({Color? color, double fontSize = 27}) =>
      AppTypography.metricValue(color: color, fontSize: fontSize);

  static TextStyle metricUnit({
    Color? color,
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w400,
  }) =>
      AppTypography.metricUnit(
        color: color,
        fontSize: fontSize,
        fontWeight: fontWeight,
      );
}

/// Bộ token màu đầy đủ cho Sleek Dark Executive (mặc định) và Clean Light Mode.
class AppPalette extends ThemeExtension<AppPalette> {
  final bool isDark;
  final Color pageBg;
  final Color sidebarBg;
  final Color surfaceBg;
  final Color cardGradientStart;
  final Color cardGradientEnd;
  final Color subtleSurface;
  final Color hoverSurface;
  final Color border;
  final Color borderHover;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color tooltipBg;
  final Color tooltipBorder;
  final Color chartGrid;
  final Color arcTrack;
  final Color shimmerBase;
  final Color shimmerHighlight;
  final Color modalScrim;
  final Color accent;
  final Color navActiveBg;

  const AppPalette({
    required this.isDark,
    required this.pageBg,
    required this.sidebarBg,
    required this.surfaceBg,
    required this.cardGradientStart,
    required this.cardGradientEnd,
    required this.subtleSurface,
    required this.hoverSurface,
    required this.border,
    required this.borderHover,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.tooltipBg,
    required this.tooltipBorder,
    required this.chartGrid,
    required this.arcTrack,
    required this.shimmerBase,
    required this.shimmerHighlight,
    required this.modalScrim,
    required this.accent,
    required this.navActiveBg,
  });

  /// Dark Mode (Mặc định) — Sleek Dark Executive + Glowing Edge, đảm bảo WCAG máy chiếu
  static const AppPalette dark = AppPalette(
    isDark: true,
    pageBg: Color(0xFF0E1015),
    sidebarBg: Color(0xFF151821),
    surfaceBg: Color(0xFF151821),
    cardGradientStart: Color(0xFF1C202B),
    cardGradientEnd: Color(0xFF171A23),
    subtleSurface: Color(0xFF1E2330),
    hoverSurface: Color(0xFF232938),
    border: Color(0x12FFFFFF),       // rgba(255,255,255,0.07)
    borderHover: Color(0x29FFFFFF),  // rgba(255,255,255,0.16)
    divider: Color(0x10FFFFFF),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFF9CA3AF),
    textMuted: Color(0xFF6B7280),
    tooltipBg: Color(0xFF0A0C12),
    tooltipBorder: Color(0x2BFFFFFF),
    chartGrid: Color(0x14FFFFFF),
    arcTrack: Color(0x1AFFFFFF),
    shimmerBase: Color(0xFF1E222E),
    shimmerHighlight: Color(0xFF2B3143),
    modalScrim: Color(0xB806080D),
    accent: Color(0xFF3B82F6),
    navActiveBg: Color(0xFF1F2433),
  );

  /// Light Mode — Sạch, sắc nét, đồng bộ cấu trúc Executive
  static const AppPalette light = AppPalette(
    isDark: false,
    pageBg: Color(0xFFF4F6F9),
    sidebarBg: Color(0xFFFFFFFF),
    surfaceBg: Color(0xFFFFFFFF),
    cardGradientStart: Color(0xFFFFFFFF),
    cardGradientEnd: Color(0xFFFAFBFD),
    subtleSurface: Color(0xFFF1F5F9),
    hoverSurface: Color(0xFFF8FAFC),
    border: Color(0xFFE2E8F0),
    borderHover: Color(0xFFCBD5E1),
    divider: Color(0xFFEDF2F7),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    textMuted: Color(0xFF94A3B8),
    tooltipBg: Color(0xFF0F172A),
    tooltipBorder: Color(0xFF334155),
    chartGrid: Color(0xFFE2E8F0),
    arcTrack: Color(0xFFE2E8F0),
    shimmerBase: Color(0xFFE9EEF5),
    shimmerHighlight: Color(0xFFF8FAFC),
    modalScrim: Color(0x700F172A),
    accent: Color(0xFF2563EB),
    navActiveBg: Color(0xFFF1F5F9),
  );

  LinearGradient get cardGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [cardGradientStart, cardGradientEnd],
      );

  List<BoxShadow> get cardShadow => isDark
      ? const [
          BoxShadow(
            color: Color(0x45000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ];

  List<BoxShadow> get cardHoverShadow => isDark
      ? const [
          BoxShadow(
            color: Color(0x60000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x120F172A),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x090F172A),
            blurRadius: 26,
            offset: Offset(0, 10),
          ),
        ];

  List<BoxShadow> glowingEdgeShadow(Color color, {double intensity = 1.0}) => [
        BoxShadow(
          color: color.withValues(alpha: (isDark ? 0.24 : 0.16) * intensity),
          blurRadius: isDark ? 18 : 14,
          spreadRadius: 0,
        ),
        ...cardShadow,
      ];

  List<BoxShadow> get modalShadow => isDark
      ? const [
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 44,
            offset: Offset(0, 20),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x240F172A),
            blurRadius: 40,
            offset: Offset(0, 20),
          ),
        ];

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? AppPalette.dark;
  }

  @override
  AppPalette copyWith({
    bool? isDark,
    Color? pageBg,
    Color? sidebarBg,
    Color? surfaceBg,
    Color? cardGradientStart,
    Color? cardGradientEnd,
    Color? subtleSurface,
    Color? hoverSurface,
    Color? border,
    Color? borderHover,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? tooltipBg,
    Color? tooltipBorder,
    Color? chartGrid,
    Color? arcTrack,
    Color? shimmerBase,
    Color? shimmerHighlight,
    Color? modalScrim,
    Color? accent,
    Color? navActiveBg,
  }) {
    return AppPalette(
      isDark: isDark ?? this.isDark,
      pageBg: pageBg ?? this.pageBg,
      sidebarBg: sidebarBg ?? this.sidebarBg,
      surfaceBg: surfaceBg ?? this.surfaceBg,
      cardGradientStart: cardGradientStart ?? this.cardGradientStart,
      cardGradientEnd: cardGradientEnd ?? this.cardGradientEnd,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      hoverSurface: hoverSurface ?? this.hoverSurface,
      border: border ?? this.border,
      borderHover: borderHover ?? this.borderHover,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      tooltipBg: tooltipBg ?? this.tooltipBg,
      tooltipBorder: tooltipBorder ?? this.tooltipBorder,
      chartGrid: chartGrid ?? this.chartGrid,
      arcTrack: arcTrack ?? this.arcTrack,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
      modalScrim: modalScrim ?? this.modalScrim,
      accent: accent ?? this.accent,
      navActiveBg: navActiveBg ?? this.navActiveBg,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      pageBg: Color.lerp(pageBg, other.pageBg, t)!,
      sidebarBg: Color.lerp(sidebarBg, other.sidebarBg, t)!,
      surfaceBg: Color.lerp(surfaceBg, other.surfaceBg, t)!,
      cardGradientStart:
          Color.lerp(cardGradientStart, other.cardGradientStart, t)!,
      cardGradientEnd: Color.lerp(cardGradientEnd, other.cardGradientEnd, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      hoverSurface: Color.lerp(hoverSurface, other.hoverSurface, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderHover: Color.lerp(borderHover, other.borderHover, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      tooltipBg: Color.lerp(tooltipBg, other.tooltipBg, t)!,
      tooltipBorder: Color.lerp(tooltipBorder, other.tooltipBorder, t)!,
      chartGrid: Color.lerp(chartGrid, other.chartGrid, t)!,
      arcTrack: Color.lerp(arcTrack, other.arcTrack, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight:
          Color.lerp(shimmerHighlight, other.shimmerHighlight, t)!,
      modalScrim: Color.lerp(modalScrim, other.modalScrim, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      navActiveBg: Color.lerp(navActiveBg, other.navActiveBg, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => AppPalette.of(this);
}

class RiskTierInfo {
  final int level;
  final String code;
  final String shortName;
  final String shortDesc;
  final String bannerTitle;
  final String badgeLabel;
  final Color accentColor;
  final Color lightTextColor;
  final Color lightBgColor;
  final Color lightBorderColor;
  final IconData icon;

  const RiskTierInfo({
    required this.level,
    required this.code,
    required this.shortName,
    required this.shortDesc,
    required this.bannerTitle,
    required this.badgeLabel,
    required this.accentColor,
    required this.lightTextColor,
    required this.lightBgColor,
    required this.lightBorderColor,
    required this.icon,
  });

  Color textFor(AppPalette p) => p.isDark ? accentColor : lightTextColor;

  Color bgFor(AppPalette p) =>
      p.isDark ? accentColor.withValues(alpha: 0.12) : lightBgColor;

  Color borderFor(AppPalette p) =>
      p.isDark ? accentColor.withValues(alpha: 0.42) : lightBorderColor;

  Color subtleTintFor(AppPalette p) =>
      p.isDark ? accentColor.withValues(alpha: 0.08) : lightBgColor;

  static const List<RiskTierInfo> allTiers = [
    RiskTierInfo(
      level: 0,
      code: 'T0',
      shortName: 'An toàn',
      shortDesc: 'Ổn định',
      bannerTitle: 'Môi trường an toàn',
      badgeLabel: 'T0 · An toàn',
      accentColor: AppColors.tier0Safe,
      lightTextColor: Color(0xFF047857),
      lightBgColor: Color(0xFFECFDF5),
      lightBorderColor: Color(0xFF6EE7B7),
      icon: Icons.verified_user_outlined,
    ),
    RiskTierInfo(
      level: 1,
      code: 'T1',
      shortName: 'Nhiệt cao',
      shortDesc: 'Tăng cao',
      bannerTitle: 'Nhiệt cao bất thường',
      badgeLabel: 'T1 · Nhiệt cao',
      accentColor: AppColors.tier1Heat,
      lightTextColor: Color(0xFFB45309),
      lightBgColor: Color(0xFFFFFBEB),
      lightBorderColor: Color(0xFFFCD34D),
      icon: Icons.warning_amber_rounded,
    ),
    RiskTierInfo(
      level: 2,
      code: 'T2',
      shortName: 'Cảnh báo sớm',
      shortDesc: 'Khí/khói',
      bannerTitle: 'Cảnh báo sớm khí/khói',
      badgeLabel: 'T2 · Cảnh báo sớm',
      accentColor: AppColors.tier2Early,
      lightTextColor: Color(0xFFC2410C),
      lightBgColor: Color(0xFFFFF7ED),
      lightBorderColor: Color(0xFFFDBA74),
      icon: Icons.cloud_outlined,
    ),
    RiskTierInfo(
      level: 3,
      code: 'T3',
      shortName: 'Nguy hiểm',
      shortDesc: 'Vượt ngưỡng',
      bannerTitle: 'Nguy hiểm — Vượt ngưỡng',
      badgeLabel: 'T3 · Nguy hiểm',
      accentColor: AppColors.tier3Danger,
      lightTextColor: Color(0xFFDC2626),
      lightBgColor: Color(0xFFFEF2F2),
      lightBorderColor: Color(0xFFFCA5A5),
      icon: Icons.error_outline_rounded,
    ),
    RiskTierInfo(
      level: 4,
      code: 'T4',
      shortName: 'Báo động cháy',
      shortDesc: 'Lửa/khói',
      bannerTitle: 'Báo động cháy khẩn cấp!',
      badgeLabel: 'T4 · Báo động cháy',
      accentColor: AppColors.tier4Alarm,
      lightTextColor: Color(0xFF991B1B),
      lightBgColor: Color(0xFFFEE2E2),
      lightBorderColor: Color(0xFFEF4444),
      icon: Icons.local_fire_department_rounded,
    ),
  ];

  static RiskTierInfo fromLevel(int level) {
    final clamped = level.clamp(0, 4);
    return allTiers[clamped];
  }
}

class AppTheme {
  static ThemeData get darkTheme {
    final base = ThemeData.dark(useMaterial3: true);
    const p = AppPalette.dark;
    return base.copyWith(
      scaffoldBackgroundColor: p.pageBg,
      colorScheme: ColorScheme.dark(
        primary: p.accent,
        surface: p.surfaceBg,
        onSurface: p.textPrimary,
        outline: p.border,
      ),
      extensions: const [AppPalette.dark],
      textTheme: AppTypography.buildTextTheme(
        base.textTheme,
        textColor: p.textPrimary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(const Color(0x38FFFFFF)),
        radius: const Radius.circular(6),
        thickness: WidgetStateProperty.all(5),
      ),
      dividerColor: p.divider,
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.tooltipBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.tooltipBorder),
        ),
        textStyle: AppTypography.sans(
          fontSize: 11.5,
          color: p.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  static ThemeData get lightTheme {
    final base = ThemeData.light(useMaterial3: true);
    const p = AppPalette.light;
    return base.copyWith(
      scaffoldBackgroundColor: p.pageBg,
      colorScheme: ColorScheme.light(
        primary: p.accent,
        surface: p.surfaceBg,
        onSurface: p.textPrimary,
        outline: p.border,
      ),
      extensions: const [AppPalette.light],
      textTheme: AppTypography.buildTextTheme(
        base.textTheme,
        textColor: p.textPrimary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(const Color(0xFFCBD5E1)),
        radius: const Radius.circular(6),
        thickness: WidgetStateProperty.all(5),
      ),
      dividerColor: p.divider,
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.tooltipBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.tooltipBorder),
        ),
        textStyle: AppTypography.sans(
          fontSize: 11.5,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
