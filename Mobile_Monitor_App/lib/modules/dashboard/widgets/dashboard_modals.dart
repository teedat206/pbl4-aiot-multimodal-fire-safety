import 'dart:typed_data';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

/// Các modal hiệu năng cao (KHÔNG dùng BackdropFilter blur toàn màn hình gây lag GPU;
/// dùng Scrim tối sắc nét + Fade + Scale 0.96 -> 1.0 tôn trọng Reduced Motion).
class DashboardModals {
  static Future<void> _showExecutiveDialog(
    BuildContext context, {
    required bool reducedMotion,
    required WidgetBuilder builder,
  }) {
    final p = context.palette;
    final effectiveReduced =
        reducedMotion || MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng hộp thoại',
      barrierColor: p.modalScrim,
      transitionDuration: effectiveReduced
          ? Duration.zero
          : const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, __) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Material(
              color: Colors.transparent,
              child: builder(ctx),
            ),
          ),
        ),
      ),
      transitionBuilder: (ctx, animation, _, child) {
        if (effectiveReduced) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  /// Modal biểu đồ chi tiết đồng bộ realtime + ngưỡng động từ Backend
  static void showMetricModal(
    BuildContext context, {
    required DashboardController controller,
    required IconData icon,
    required String title,
    required String subtitle,
    required double Function() valueGetter,
    required String Function(double) valueFormatter,
    required String unitText,
    required String Function(double) statusPillTextBuilder,
    required Color Function(double) statusPillColorBuilder,
    required Color lineColor,
    required Color thresholdColor,
    required double thresholdValue,
    required String thresholdLegend,
    double Function()? thresholdValueGetter,
    String Function(double)? thresholdLegendBuilder,
    required double minY,
    required double maxY,
    required double yInterval,
    required List<FlSpot> Function() spotsGetter,
  }) {
    String fmtStat(double v) => unitText == '°C'
        ? DashboardController.formatDecimalVi(v)
        : v.toStringAsFixed(0);

    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) => Obx(() {
        final p = ctx.palette;
        final reduced = controller.reducedMotion.value;
        final bool hasData = controller.hasData;
        final double currentVal = valueGetter();
        final double activeThreshold = thresholdValueGetter != null
            ? thresholdValueGetter()
            : thresholdValue;
        final String activeThresholdLegend = thresholdLegendBuilder != null
            ? thresholdLegendBuilder(activeThreshold)
            : thresholdLegend;
        final String valueText = hasData ? valueFormatter(currentVal) : '--';
        final String statusPillText =
            hasData ? statusPillTextBuilder(currentVal) : 'Đang chờ dữ liệu';
        final Color statusPillColor =
            hasData ? statusPillColorBuilder(currentVal) : p.textMuted;
        final List<FlSpot> spots = spotsGetter();
        final timestamps = controller.sampleTimestamps.toList();
        final String updatedLabel = controller.lastUpdatedText;

        final indexedSpots = List<FlSpot>.generate(
          spots.length,
          (i) => FlSpot(i.toDouble(), spots[i].y),
        );
        const double minX = 0;
        final double maxX = indexedSpots.length > 1
            ? (indexedSpots.length - 1).toDouble()
            : 1.0;
        final double baseMaxY =
            activeThreshold * 1.15 > maxY ? (activeThreshold * 1.2) : maxY;
        final double effectiveMaxY = indexedSpots.isEmpty
            ? baseMaxY
            : indexedSpots
                .map((s) => s.y)
                .fold<double>(baseMaxY, (prev, el) => el > prev ? (el * 1.15) : prev);

        final double minVal = spots.isEmpty
            ? 0
            : spots.map((e) => e.y).reduce((a, b) => a < b ? a : b);
        final double maxVal = spots.isEmpty
            ? 0
            : spots.map((e) => e.y).reduce((a, b) => a > b ? a : b);
        final double avgVal = spots.isEmpty
            ? 0
            : spots.map((e) => e.y).reduce((a, b) => a + b) / spots.length;

        return Container(
          constraints: const BoxConstraints(maxWidth: 780),
          decoration: BoxDecoration(
            gradient: p.cardGradient,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: p.borderHover),
            boxShadow: p.modalShadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: lineColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: lineColor.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Icon(icon, size: 18, color: lineColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppTextStyles.modalTitle(
                              color: p.textPrimary,
                              fontSize: 16.5,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: AppTextStyles.subtitle(
                              fontSize: 12,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    EnterpriseIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Đóng',
                      reducedMotion: reduced,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Current value + Min/Avg/Max strip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  decoration: BoxDecoration(
                    color: p.subtleSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Giá trị hiện tại',
                            style: AppTextStyles.sans(
                              fontSize: 11,
                              color: p.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                valueText,
                                style: AppTextStyles.metricValue(
                                  color: p.textPrimary,
                                  fontSize: 30,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                unitText,
                                style: AppTextStyles.metricUnit(
                                  color: p.textSecondary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Wrap(
                          spacing: 18,
                          runSpacing: 6,
                          children: [
                            _miniStat(
                              ctx,
                              'Thấp nhất',
                              hasData ? '${fmtStat(minVal)} $unitText' : '--',
                            ),
                            _miniStat(
                              ctx,
                              'Trung bình',
                              hasData ? '${fmtStat(avgVal)} $unitText' : '--',
                            ),
                            _miniStat(
                              ctx,
                              'Cao nhất',
                              hasData ? '${fmtStat(maxVal)} $unitText' : '--',
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: statusPillColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: statusPillColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          statusPillText,
                          style: AppTextStyles.sans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: statusPillColor,
                            tabularFigures: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Chart bar
                Row(
                  children: [
                    Text(
                      'Cửa sổ dữ liệu gần nhất',
                      style: AppTextStyles.cardTitle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      controller.timeWindowRangeText,
                      style: timestamps.isEmpty
                          ? AppTextStyles.subtitle(
                              fontSize: 11,
                              color: p.textSecondary,
                              tabularFigures: true,
                            )
                          : AppTextStyles.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: p.textSecondary,
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                SizedBox(
                  height: 230,
                  child: RepaintBoundary(
                    child: LineChart(
                      LineChartData(
                        minX: minX,
                        maxX: maxX,
                        minY: minY,
                        maxY: effectiveMaxY,
                        clipData: const FlClipData.all(),
                        lineTouchData: LineTouchData(
                          enabled: true,
                          handleBuiltInTouches: true,
                          getTouchedSpotIndicator: (_, spotIndexes) =>
                              spotIndexes
                                  .map(
                                    (_) => TouchedSpotIndicatorData(
                                      FlLine(
                                        color: lineColor.withValues(alpha: 0.5),
                                        strokeWidth: 1.2,
                                        dashArray: [3, 3],
                                      ),
                                      FlDotData(
                                        show: true,
                                        getDotPainter: (_, __, ___, ____) =>
                                            FlDotCirclePainter(
                                          radius: 4.5,
                                          color: lineColor,
                                          strokeWidth: 2.5,
                                          strokeColor: p.surfaceBg,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) => p.tooltipBg,
                            tooltipRoundedRadius: 8,
                            tooltipMargin: 10,
                            tooltipPadding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 7),
                            tooltipBorder: BorderSide(
                              color: p.tooltipBorder,
                              width: 0.9,
                            ),
                            maxContentWidth: 190,
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipItems: (touchedSpots) =>
                                touchedSpots.map((ts) {
                              final idx = ts.spotIndex;
                              final timeStr =
                                  (idx >= 0 && idx < timestamps.length)
                                      ? DashboardController.formatHms(
                                          timestamps[idx])
                                      : '--:--:--';
                              final valFormatted = unitText == '°C'
                                  ? DashboardController.formatDecimalVi(ts.y)
                                  : ts.y.toStringAsFixed(0);
                              return LineTooltipItem(
                                '$timeStr · UTC+7\n',
                                AppTextStyles.mono(
                                  color: const Color(0xFF9CA3AF),
                                  fontSize: 10,
                                ),
                                children: [
                                  TextSpan(
                                    text: '$valFormatted $unitText',
                                    style: AppTextStyles.numeric(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: yInterval,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: p.chartGrid,
                            strokeWidth: 0.7,
                          ),
                        ),
                        extraLinesData: ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: activeThreshold,
                              color: thresholdColor,
                              strokeWidth: 1.4,
                              dashArray: [6, 4],
                              label: HorizontalLineLabel(
                                show: true,
                                alignment: Alignment.topRight,
                                padding: const EdgeInsets.only(
                                    right: 6, bottom: 3),
                                style: AppTextStyles.sans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: thresholdColor,
                                  tabularFigures: true,
                                ),
                                labelResolver: (_) => activeThresholdLegend,
                              ),
                            ),
                          ],
                        ),
                        titlesData: FlTitlesData(
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: yInterval,
                              reservedSize: 40,
                              getTitlesWidget: (v, _) => Text(
                                '${v.toInt()}',
                                style: AppTextStyles.numeric(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w400,
                                  color: p.textMuted,
                                ),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 22,
                              interval: (maxX / 5).clamp(1.0, 100.0),
                              getTitlesWidget: (v, meta) {
                                final idx = v.round();
                                if (idx < 0 || idx >= timestamps.length) {
                                  return const SizedBox.shrink();
                                }
                                return SideTitleWidget(
                                  axisSide: meta.axisSide,
                                  space: 6,
                                  fitInside: SideTitleFitInsideData.fromTitleMeta(
                                      meta),
                                  child: Text(
                                    controller.formatAxisTime(timestamps[idx]),
                                    style: AppTextStyles.mono(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: p.textMuted,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          if (indexedSpots.isNotEmpty)
                            LineChartBarData(
                              spots: indexedSpots,
                              isCurved: true,
                              curveSmoothness: 0.25,
                              preventCurveOverShooting: true,
                              color: lineColor,
                              barWidth: 2.4,
                              dotData: const FlDotData(show: false),
                              belowBarData: BarAreaData(
                                show: true,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    lineColor.withValues(alpha: 0.18),
                                    lineColor.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      duration: Duration.zero,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Legend
                Row(
                  children: [
                    _legendLine(ctx, lineColor, 'Giá trị đo', dashed: false),
                    const SizedBox(width: 18),
                    _legendLine(ctx, thresholdColor, activeThresholdLegend,
                        dashed: true),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: p.divider),
                const SizedBox(height: 12),

                // Footer
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Cập nhật ',
                              style: AppTextStyles.subtitle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                            TextSpan(
                              text: updatedLabel,
                              style: AppTextStyles.mono(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: p.textPrimary,
                              ),
                            ),
                            TextSpan(
                              text: ' · UTC+7',
                              style: AppTextStyles.subtitle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    EnterpriseButton(
                      label: 'Đóng',
                      variant: EnterpriseButtonVariant.secondary,
                      reducedMotion: reduced,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// Modal xem nhanh ảnh Snapshot khi click `Xem ảnh` ngay trên Nhật ký cảnh báo
  static void showSnapshotPreviewModal(
    BuildContext context, {
    required DashboardController controller,
    String? initialSnapshotId,
  }) {
    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) => _QuickSnapshotDialog(
        controller: controller,
        initialSnapshotId: initialSnapshotId,
      ),
    );
  }

  /// Modal soi bối cảnh sự cố khi click vào Incident Marker (`T2 / T3 / T4`) trên biểu đồ
  static void showIncidentEvidenceModal(
    BuildContext context, {
    required DashboardController controller,
    required IncidentRecord incident,
  }) {
    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) => _IncidentEvidenceDialog(
        controller: controller,
        incident: incident,
      ),
    );
  }

  /// Lightbox phóng to ảnh snapshot bằng InteractiveViewer
  static void showZoomedImageModal(
    BuildContext context, {
    required DashboardController controller,
    String? imageUrl,
    Uint8List? imageBytes,
    required String title,
  }) {
    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) {
        final p = ctx.palette;
        final reduced = controller.reducedMotion.value;
        return Container(
          constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 740),
          decoration: BoxDecoration(
            gradient: p.cardGradient,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: p.borderHover),
            boxShadow: p.modalShadow,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.zoom_in_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.modalTitle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  if (imageUrl != null && imageUrl.isNotEmpty) ...[
                    EnterpriseButton(
                      label: 'Tải ảnh',
                      icon: Icons.download_rounded,
                      variant: EnterpriseButtonVariant.secondary,
                      compact: true,
                      reducedMotion: reduced,
                      onTap: () => controller.openOrDownloadSnapshot(
                        imageUrl,
                        download: true,
                        fileName: imageUrl.split('/').last,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  EnterpriseIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    reducedMotion: reduced,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: p.pageBg,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: p.border),
                    ),
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: imageBytes != null && imageBytes.isNotEmpty
                          ? Image.memory(
                              imageBytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            )
                          : (imageUrl != null && imageUrl.isNotEmpty
                              ? Image.network(
                                  imageUrl,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                )
                              : const SizedBox.shrink()),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Modal danh sách phím tắt toàn cục (mở bằng phím `?` hoặc icon bàn phím)
  static void showShortcutsHelpModal(
    BuildContext context, {
    required DashboardController controller,
  }) {
    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) {
        final p = ctx.palette;
        final reduced = controller.reducedMotion.value;
        const rows = <(String, String)>[
          ('F', 'Bật / Tắt Chế độ Trình chiếu (Kiosk Mode)'),
          ('Esc', 'Thoát Chế độ Trình chiếu (khi không có hộp thoại)'),
          ('M', 'Tắt / Bật nhanh âm thanh còi cảnh báo'),
          ('D', 'Chuyển nhanh Dark Mode ↔ Light Mode'),
          ('Space', 'Tạm dừng / Tiếp tục Biểu đồ tổng hợp'),
          ('?', 'Mở bảng tra cứu phím tắt này'),
        ];

        return Container(
          constraints: const BoxConstraints(maxWidth: 480),
          decoration: BoxDecoration(
            gradient: p.cardGradient,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: p.borderHover),
            boxShadow: p.modalShadow,
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Icon(Icons.keyboard_outlined,
                        size: 17, color: p.accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Phím tắt bàn phím',
                          style: AppTextStyles.modalTitle(
                            color: p.textPrimary,
                            fontSize: 15.5,
                          ),
                        ),
                        Text(
                          'Điều khiển nhanh khi thuyết trình & giám sát',
                          style: AppTextStyles.subtitle(
                            fontSize: 11.5,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  EnterpriseIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    reducedMotion: reduced,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: p.divider),
              const SizedBox(height: 10),
              for (final (keyLabel, desc) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 56),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.subtleSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: p.borderHover),
                        ),
                        child: Text(
                          keyLabel,
                          style: AppTextStyles.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          desc,
                          style: AppTextStyles.sans(
                            fontSize: 12.5,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Divider(height: 1, color: p.divider),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 14, color: p.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tự động vô hiệu hóa khi đang nhập trong ô văn bản.',
                      style: AppTextStyles.sans(
                        fontSize: 11,
                        color: p.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  EnterpriseButton(
                    label: 'Đóng',
                    variant: EnterpriseButtonVariant.secondary,
                    compact: true,
                    reducedMotion: reduced,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  /// Dialog đổi nhanh Server URL (Cloudflare Tunnel / LAN / Localhost), lưu localStorage & kết nối lại ngay (D2)
  static void showQuickServerUrlModal(
    BuildContext context, {
    required DashboardController controller,
  }) {
    _showExecutiveDialog(
      context,
      reducedMotion: controller.reducedMotion.value,
      builder: (ctx) => _QuickServerUrlDialog(controller: controller),
    );
  }

  static Widget _miniStat(BuildContext context, String label, String value) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.sans(fontSize: 10.5, color: p.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyles.numeric(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ],
    );
  }

  static Widget _legendLine(
    BuildContext context,
    Color color,
    String label, {
    required bool dashed,
  }) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!dashed)
          Container(width: 16, height: 2.2, color: color)
        else
          Row(
            children: [
              Container(width: 5, height: 2, color: color),
              const SizedBox(width: 3),
              Container(width: 5, height: 2, color: color),
            ],
          ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTextStyles.sans(fontSize: 11, color: p.textSecondary),
        ),
      ],
    );
  }
}

class _QuickServerUrlDialog extends StatefulWidget {
  final DashboardController controller;

  const _QuickServerUrlDialog({required this.controller});

  @override
  State<_QuickServerUrlDialog> createState() => _QuickServerUrlDialogState();
}

class _QuickServerUrlDialogState extends State<_QuickServerUrlDialog> {
  late final TextEditingController _urlCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.controller.serverHost.value);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.updateServerHost(_urlCtrl.text.trim());
      if (mounted) {
        widget.controller.showShortcutToast('Đã cập nhật & đang kết nối lại');
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = widget.controller.reducedMotion.value ||
        MediaQuery.disableAnimationsOf(context);

    return Container(
      constraints: const BoxConstraints(maxWidth: 500),
      decoration: BoxDecoration(
        gradient: p.cardGradient,
        borderRadius: BorderRadius.circular(AppRadius.modal),
        border: Border.all(color: p.borderHover),
        boxShadow: p.modalShadow,
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: p.accent.withValues(alpha: 0.30)),
                ),
                child: Icon(Icons.link_rounded, size: 17, color: p.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cấu hình Server URL',
                      style: AppTextStyles.modalTitle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                      ),
                    ),
                    Text(
                      'Dán link trycloudflare.com hoặc địa chỉ LAN — tự lưu vào trình duyệt.',
                      style: AppTextStyles.subtitle(
                        fontSize: 11.5,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              EnterpriseIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Đóng',
                reducedMotion: reduced,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _urlCtrl,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            style: AppTextStyles.mono(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: p.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'https://your-tunnel.trycloudflare.com',
              hintStyle: AppTextStyles.mono(
                fontSize: 12,
                color: p.textMuted,
              ),
              filled: true,
              fillColor: p.subtleSurface,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: p.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: p.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide(color: p.accent, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              EnterpriseButton(
                label: 'Localhost :5122',
                variant: EnterpriseButtonVariant.ghost,
                compact: true,
                reducedMotion: reduced,
                onTap: () => _urlCtrl.text = 'http://localhost:5122',
              ),
              EnterpriseButton(
                label: 'LAN',
                variant: EnterpriseButtonVariant.ghost,
                compact: true,
                reducedMotion: reduced,
                onTap: () =>
                    _urlCtrl.text = 'http://${AppConstants.defaultLanHost}:5122',
              ),
              EnterpriseButton(
                label: 'Cloudflare Tunnel',
                variant: EnterpriseButtonVariant.ghost,
                compact: true,
                reducedMotion: reduced,
                onTap: () =>
                    _urlCtrl.text = 'https://your-tunnel.trycloudflare.com',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              EnterpriseButton(
                label: 'Hủy',
                variant: EnterpriseButtonVariant.secondary,
                reducedMotion: reduced,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),
              EnterpriseButton(
                label: _saving ? 'Đang kết nối...' : 'Lưu & Kết nối lại',
                icon: Icons.check_rounded,
                variant: EnterpriseButtonVariant.primary,
                reducedMotion: reduced,
                onTap: _saving ? null : _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickSnapshotDialog extends StatefulWidget {
  final DashboardController controller;
  final String? initialSnapshotId;

  const _QuickSnapshotDialog({
    required this.controller,
    this.initialSnapshotId,
  });

  @override
  State<_QuickSnapshotDialog> createState() => _QuickSnapshotDialogState();
}

class _QuickSnapshotDialogState extends State<_QuickSnapshotDialog> {
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialSnapshotId;
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final p = context.palette;
      final reduced = widget.controller.reducedMotion.value;
      final items = widget.controller.snapshotHistory.toList();
      SnapshotItem? current;
      if (items.isNotEmpty) {
        if (_selectedId != null) {
          final match = items.where((e) => e.id == _selectedId);
          current = match.isNotEmpty ? match.first : items.first;
        } else {
          current = items.first;
        }
      }
      final tier = current != null ? RiskTierInfo.fromLevel(current.level) : null;
      final resolvedUrl = AppConstants.resolveSnapshotUrl(current?.snapshotUrl);

      return Container(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 620),
        decoration: BoxDecoration(
          gradient: p.cardGradient,
          borderRadius: BorderRadius.circular(AppRadius.modal),
          border: Border.all(color: p.borderHover),
          boxShadow: p.modalShadow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.photo_camera_outlined, size: 18, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Xem nhanh ảnh Snapshot',
                      style: AppTextStyles.modalTitle(color: p.textPrimary),
                    ),
                  ),
                  if (current != null && tier != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tier.bgFor(p),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: tier.borderFor(p)),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: DashboardController.formatHms(
                                  current.timestamp),
                              style: AppTextStyles.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: tier.textFor(p),
                              ),
                            ),
                            TextSpan(
                              text: ' · ${tier.badgeLabel}',
                              style: AppTextStyles.sans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: tier.textFor(p),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  EnterpriseIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    reducedMotion: reduced,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: p.pageBg,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: p.border),
                    ),
                    child: current != null &&
                            current.snapshotBytes != null &&
                            current.snapshotBytes!.isNotEmpty
                        ? Image.memory(
                            current.snapshotBytes!,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          )
                        : (resolvedUrl != null
                            ? Image.network(
                                resolvedUrl,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                loadingBuilder: (_, child, progress) {
                                  if (progress == null) return child;
                                  return Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: p.accent,
                                    ),
                                  );
                                },
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(
                                    'Không tải được ảnh snapshot.',
                                    style: AppTextStyles.sans(
                                      fontSize: 12.5,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                              )
                            : Center(
                                child: Text(
                                  'Chưa có ảnh snapshot cho mốc thời gian này.',
                                  style: AppTextStyles.sans(
                                    fontSize: 12.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              )),
                  ),
                ),
              ),
              if (current != null && current.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  current.note,
                  style: AppTextStyles.sans(
                    fontSize: 12,
                    color: p.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  EnterpriseButton(
                    label: 'Mở toàn bộ lịch sử',
                    icon: Icons.photo_library_outlined,
                    variant: EnterpriseButtonVariant.ghost,
                    reducedMotion: reduced,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.controller.selectTab(DashboardNavTab.snapshots);
                    },
                  ),
                  const SizedBox(width: 8),
                  EnterpriseButton(
                    label: 'Đóng',
                    variant: EnterpriseButtonVariant.secondary,
                    reducedMotion: reduced,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _IncidentEvidenceDialog extends StatelessWidget {
  final DashboardController controller;
  final IncidentRecord incident;

  const _IncidentEvidenceDialog({
    required this.controller,
    required this.incident,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = controller.reducedMotion.value;
    final tier = RiskTierInfo.fromLevel(incident.level);
    final timeStr = DashboardController.formatHms(incident.timestamp);
    final resolvedUrl = AppConstants.resolveSnapshotUrl(incident.snapshotUrl);
    final hasBytes =
        incident.snapshotBytes != null && incident.snapshotBytes!.isNotEmpty;
    final hasImage = incident.level > 0 && (hasBytes || resolvedUrl != null);

    final String visionDetail = incident.yoloConf > 0
        ? '${incident.aiVisionStatus} (${(incident.yoloConf * 100).round()}%)'
        : incident.aiVisionStatus;

    final Widget metricsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: tier.subtleTintFor(p),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: tier.borderFor(p)),
          ),
          child: Row(
            children: [
              Icon(tier.icon, size: 17, color: tier.accentColor),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  incident.decision.isNotEmpty
                      ? incident.decision
                      : tier.bannerTitle,
                  style: AppTextStyles.sans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _evidenceTile(
                context,
                icon: Icons.thermostat_outlined,
                color: AppColors.tempColor,
                label: 'Nhiệt độ',
                value:
                    '${DashboardController.formatDecimalVi(incident.temperature)} °C',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _evidenceTile(
                context,
                icon: Icons.water_drop_outlined,
                color: AppColors.humidityColor,
                label: 'Độ ẩm',
                value: '${incident.humidity.toStringAsFixed(0)}%',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _evidenceTile(
                context,
                icon: Icons.air_outlined,
                color: AppColors.gasColor,
                label: 'Khí Gas / Khói',
                value: '${incident.gasPpm.toStringAsFixed(0)} ppm',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _evidenceTile(
                context,
                icon: incident.yoloClass > 0
                    ? Icons.local_fire_department_rounded
                    : Icons.videocam_outlined,
                color: incident.yoloClass > 0
                    ? AppColors.tier3Danger
                    : AppColors.tier0Safe,
                label: 'AI Vision',
                value: visionDetail,
                monoValue: false,
              ),
            ),
          ],
        ),
      ],
    );

    final Widget snapshotSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.pageBg,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: p.border),
            ),
            child: hasBytes
                ? Image.memory(
                    incident.snapshotBytes!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  )
                : (resolvedUrl != null
                    ? Image.network(
                        resolvedUrl,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        loadingBuilder: (_, child, progress) {
                          if (progress == null) return child;
                          return Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => Center(
                          child: Text(
                            'Không tải được ảnh snapshot.',
                            style: AppTextStyles.sans(
                              fontSize: 12,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_camera_outlined,
                                size: 26, color: p.textMuted),
                            const SizedBox(height: 6),
                            Text(
                              'Chưa có ảnh snapshot cho sự cố này',
                              style: AppTextStyles.sans(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )),
          ),
        ),
        if (hasImage) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: EnterpriseButton(
                  label: 'Phóng to',
                  icon: Icons.zoom_in_rounded,
                  variant: EnterpriseButtonVariant.secondary,
                  compact: true,
                  reducedMotion: reduced,
                  onTap: () => DashboardModals.showZoomedImageModal(
                    context,
                    controller: controller,
                    imageUrl: resolvedUrl,
                    imageBytes: incident.snapshotBytes,
                    title: 'Snapshot sự cố $timeStr · ${tier.badgeLabel}',
                  ),
                ),
              ),
              if (resolvedUrl != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: EnterpriseButton(
                    label: 'Tải ảnh',
                    icon: Icons.download_rounded,
                    variant: EnterpriseButtonVariant.accentTint,
                    compact: true,
                    reducedMotion: reduced,
                    onTap: () => controller.openOrDownloadSnapshot(
                      resolvedUrl,
                      download: true,
                      fileName: resolvedUrl.split('/').last,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final wide = constraints.maxWidth >= 740;
        return Container(
          constraints: BoxConstraints(
            maxWidth: wide ? 860 : 540,
            maxHeight: 680,
          ),
          decoration: BoxDecoration(
            gradient: p.cardGradient,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: tier.borderFor(p)),
            boxShadow: p.modalShadow,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: tier.accentColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: tier.borderFor(p)),
                      ),
                      child: Icon(tier.icon, size: 18, color: tier.accentColor),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bối cảnh sự cố · ${tier.badgeLabel}',
                            style: AppTextStyles.modalTitle(
                              color: p.textPrimary,
                              fontSize: 15.5,
                            ),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Thời điểm ',
                                  style: AppTextStyles.subtitle(
                                    fontSize: 11,
                                    color: p.textSecondary,
                                  ),
                                ),
                                TextSpan(
                                  text: timeStr,
                                  style: AppTextStyles.mono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: p.textSecondary,
                                  ),
                                ),
                                TextSpan(
                                  text: ' · UTC+7',
                                  style: AppTextStyles.subtitle(
                                    fontSize: 11,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    EnterpriseIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Đóng',
                      reducedMotion: reduced,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: p.divider),
                const SizedBox(height: 14),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 52, child: metricsSection),
                      const SizedBox(width: 16),
                      Expanded(flex: 48, child: snapshotSection),
                    ],
                  )
                else ...[
                  metricsSection,
                  const SizedBox(height: 14),
                  snapshotSection,
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    EnterpriseButton(
                      label: 'Đóng',
                      variant: EnterpriseButtonVariant.secondary,
                      reducedMotion: reduced,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _evidenceTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    bool monoValue = true,
  }) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: p.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13.5, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.sans(
                    fontSize: 10.5,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: monoValue
                ? AppTextStyles.numeric(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                    height: 1.2,
                  )
                : AppTextStyles.sans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                    height: 1.3,
                  ),
          ),
        ],
      ),
    );
  }
}
