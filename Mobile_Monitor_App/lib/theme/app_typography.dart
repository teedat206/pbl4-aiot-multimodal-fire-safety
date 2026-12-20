import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Hệ thống Typography chuẩn hóa tập trung cho PBL4 Fire Safety Monitor:
///
/// 1. `Be Vietnam Pro` — 100% tiếng Việt, tiêu đề, nhãn, badge, trạng thái, Sidebar & Cài đặt.
/// 2. `Be Vietnam Pro` + `tabularFigures` — Số đo lớn (`42,8`, `58`, `119`), Arc Gauge,
///    Min/Max, Rate-of-Rise và số đếm sự kiện (giữ dấu phẩy tự nhiên, không nhảy cột ngang).
/// 3. `JetBrains Mono` + `tabularFigures` — CHỈ dành cho timestamp/đồng hồ, mã thiết bị,
///    nhãn kỹ thuật Zone Radar (`FOV 80°`, `ZONE-A1`), URL/endpoint và mã cấp độ độc lập (`T0`–`T4`).
class AppTypography {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextTheme buildTextTheme(TextTheme base, {required Color textColor}) {
    return GoogleFonts.beVietnamProTextTheme(base).apply(
      bodyColor: textColor,
      displayColor: textColor,
    );
  }

  static String? get primaryFontFamily => GoogleFonts.beVietnamPro().fontFamily;

  /// Vai trò 1: Chữ tiếng Việt, tiêu đề, nhãn, trạng thái & badge (`Be Vietnam Pro`).
  static TextStyle sans({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
    bool tabularFigures = false,
  }) {
    return GoogleFonts.beVietnamPro(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabularFigures ? tabular : null,
    );
  }

  /// Vai trò 2: Số đo lớn, vòng cung Arc Gauge, Min/Max, Rate-of-Rise, số đếm (`Be Vietnam Pro` + `tabularFigures`).
  static TextStyle numeric({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.beVietnamPro(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular,
    );
  }

  /// Vai trò 3: CHỈ dùng cho timestamp/đồng hồ, mã thiết bị, nhãn kỹ thuật Zone Radar,
  /// URL/endpoint và mã cấp độ độc lập (`T0`–`T4`), phím tắt (`JetBrains Mono` + `tabularFigures`).
  static TextStyle mono({
    double fontSize = 11.5,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular,
    );
  }

  // ─── Semantic Hierarchy Presets ─────────────────────────────────────

  /// Tiêu đề trang (`w600`, `letterSpacing: -0.2`, `height: 1.3`)
  static TextStyle pageTitle({Color? color, double fontSize = 16}) => sans(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: -0.2,
        height: 1.3,
      );

  /// Tiêu đề thẻ (`w600`, `letterSpacing: -0.2`, `height: 1.3`)
  static TextStyle cardTitle({Color? color, double fontSize = 13.5}) => sans(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: -0.2,
        height: 1.3,
      );

  /// Tiêu đề modal (`w600`, `letterSpacing: -0.2`, `height: 1.3`)
  static TextStyle modalTitle({Color? color, double fontSize = 16}) => sans(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: -0.2,
        height: 1.3,
      );

  /// Nhãn phụ & metadata (`w400`, `height: 1.4`)
  static TextStyle subtitle({
    Color? color,
    double fontSize = 11.5,
    bool tabularFigures = false,
  }) =>
      sans(
        fontSize: fontSize,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.4,
        tabularFigures: tabularFigures,
      );

  /// Số đo lớn trên 4 thẻ cảm biến & modal (`Be Vietnam Pro` + `tabularFigures`, `w600`, `letterSpacing: -0.5`, `height: 1.1`)
  static TextStyle metricValue({Color? color, double fontSize = 27}) => numeric(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: -0.5,
        height: 1.1,
      );

  /// Đơn vị đo đi kèm (`°C`, `%`, `ppm`) — `Be Vietnam Pro`, `w400`–`w500`, cỡ nhỏ & dịu hơn
  static TextStyle metricUnit({
    Color? color,
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w400,
  }) =>
      sans(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: 1.2,
      );
}
