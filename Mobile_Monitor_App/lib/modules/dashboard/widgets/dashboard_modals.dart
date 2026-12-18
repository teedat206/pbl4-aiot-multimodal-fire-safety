import 'dart:ui' show ImageFilter;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

class DashboardModals {
  /// Helper chung tạo Frosted Backdrop (blur sigma 6) + Scale/Fade animation 200ms
  static Future<void> _showFrostedDialog(
    BuildContext context, {
    required WidgetBuilder builder,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng hộp thoại',
      barrierColor: const Color(0x520F172A),
      transitionDuration: const Duration(milliseconds: 200),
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
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 6.0 * curved.value,
            sigmaY: 6.0 * curved.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
  }

  /// 02–05: Modal biểu đồ chi tiết đồng bộ realtime theo `controller.lastUpdatedAt`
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
    bool showVisionChips = false,
  }) {
    String fmtStat(double v) => unitText == '°C'
        ? DashboardController.formatDecimalVi(v)
        : v.toStringAsFixed(0);

    _showFrostedDialog(
      context,
      builder: (ctx) => Obx(() {
        final bool hasData = controller.hasData;
        final double currentVal = valueGetter();
        final double activeThreshold =
            thresholdValueGetter != null ? thresholdValueGetter() : thresholdValue;
        final String activeThresholdLegend = thresholdLegendBuilder != null
            ? thresholdLegendBuilder(activeThreshold)
            : thresholdLegend;
        final String valueText = hasData ? valueFormatter(currentVal) : '--';
        final String statusPillText =
            hasData ? statusPillTextBuilder(currentVal) : 'Đang chờ dữ liệu';
        final Color statusPillColor =
            hasData ? statusPillColorBuilder(currentVal) : AppColors.textMuted;
        final List<FlSpot> spots = spotsGetter();
        final timestamps = controller.sampleTimestamps.toList();
        final String updatedLabel = controller.lastUpdatedText;

        // Chuẩn hóa trục X về cửa sổ chỉ số cố định 0..length-1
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
          constraints: const BoxConstraints(maxWidth: 760),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(AppRadius.modal),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.modal,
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
                      color: lineColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                          color: lineColor.withValues(alpha: 0.22)),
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
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  EnterpriseIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Current value + mini stats strip
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  color: AppColors.pageBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Giá trị hiện tại',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              valueText,
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.6,
                                fontFeatures: AppTextStyles.tabular,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              unitText,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _miniStat('Thấp nhất', '${fmtStat(minVal)} $unitText'),
                          _miniStat('Trung bình', '${fmtStat(avgVal)} $unitText'),
                          _miniStat('Cao nhất', '${fmtStat(maxVal)} $unitText'),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusPillColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: statusPillColor.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        statusPillText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: statusPillColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (showVisionChips) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _infoChip(
                      'YOLO Class: ${controller.yoloClass.value} (${controller.yoloClassLabel.value})',
                      AppColors.riskColor,
                    ),
                    _infoChip(
                      'Độ tin cậy: ${(controller.yoloConf.value * 100).toStringAsFixed(1)}%',
                      AppColors.primaryBlue,
                    ),
                    _infoChip(
                      'Diện tích BBox: ${(controller.bboxArea.value * 100).toStringAsFixed(1)}%',
                      AppColors.gasColor,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // Chart title bar
              Row(
                children: [
                  const Text(
                    'Cửa sổ dữ liệu gần nhất',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    controller.timeWindowRangeText,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontFeatures: AppTextStyles.tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Interactive LineChart
              SizedBox(
                height: 230,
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
                      getTouchedSpotIndicator: (barData, spotIndexes) =>
                          spotIndexes
                              .map(
                                (_) => TouchedSpotIndicatorData(
                                  FlLine(
                                    color: lineColor.withValues(alpha: 0.45),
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
                                      strokeColor: Colors.white,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => AppColors.tooltipBg,
                        tooltipRoundedRadius: 8,
                        tooltipMargin: 10,
                        tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 7),
                        tooltipBorder: const BorderSide(
                          color: Color(0xFF334155),
                          width: 0.8,
                        ),
                        maxContentWidth: 190,
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItems: (touchedSpots) =>
                            touchedSpots.map((ts) {
                          final idx = ts.spotIndex;
                          final timeStr = (idx >= 0 && idx < timestamps.length)
                              ? DashboardController.formatHms(timestamps[idx])
                              : '--:--:--';
                          final valFormatted = unitText == '°C'
                              ? DashboardController.formatDecimalVi(ts.y)
                              : ts.y.toStringAsFixed(0);
                          return LineTooltipItem(
                            '$timeStr · UTC+7\n',
                            const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 10,
                              fontFeatures: AppTextStyles.tabular,
                            ),
                            children: [
                              TextSpan(
                                text: '$valFormatted $unitText',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTextStyles.tabular,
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
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: Color(0xFFE2E8F0),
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
                            padding:
                                const EdgeInsets.only(right: 6, bottom: 3),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: thresholdColor,
                              backgroundColor: Colors.white,
                              fontFeatures: AppTextStyles.tabular,
                            ),
                            labelResolver: (_) => ' $activeThresholdLegend ',
                          ),
                        ),
                      ],
                    ),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: yInterval,
                          reservedSize: 36,
                          getTitlesWidget: (v, _) => Text(
                            '${v.toInt()}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                              fontFeatures: AppTextStyles.tabular,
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
                              fitInside:
                                  SideTitleFitInsideData.fromTitleMeta(meta),
                              child: Text(
                                controller.formatAxisTime(timestamps[idx]),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textMuted,
                                  fontFeatures: AppTextStyles.tabular,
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
                                lineColor.withValues(alpha: 0.16),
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
              const SizedBox(height: 12),

              // Legend
              Row(
                children: [
                  _legendLine(lineColor, 'Giá trị đo', dashed: false),
                  const SizedBox(width: 18),
                  _legendLine(thresholdColor, activeThresholdLegend, dashed: true),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // Footer
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cập nhật $updatedLabel · UTC+7',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                        fontFeatures: AppTextStyles.tabular,
                      ),
                    ),
                  ),
                  EnterpriseButton(
                    label: 'Đóng',
                    variant: EnterpriseButtonVariant.secondary,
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

  /// 06: Modal Lịch sử snapshot — bản rộng ~1020px chia 2 cột trên desktop
  static void showSnapshotHistoryModal(
    BuildContext context, {
    required DashboardController controller,
    String? initialSnapshotId,
  }) {
    _showFrostedDialog(
      context,
      builder: (ctx) => _SnapshotHistoryDialog(
        controller: controller,
        initialSnapshotId: initialSnapshotId,
      ),
    );
  }

  /// 07: Modal Cấu hình kết nối Backend
  static void showConnectionConfigModal(
    BuildContext context, {
    required DashboardController controller,
  }) {
    final textCtrl = TextEditingController(text: controller.serverHost.value);

    _showFrostedDialog(
      context,
      builder: (ctx) => Container(
        constraints: const BoxConstraints(maxWidth: 500),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(AppRadius.modal),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.modal,
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(Icons.link_rounded,
                        size: 18, color: AppColors.textPrimary),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cấu hình kết nối',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Text(
                          'Thiết lập địa chỉ Backend .NET để nhận luồng SignalR.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  EnterpriseIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Current status strip
              Obx(() {
                final online = controller.isConnected.value;
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: online ? AppColors.onlineBg : AppColors.pageBackground,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color:
                          online ? const Color(0xFF86EFAC) : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      PulsingStatusDot(
                        color:
                            online ? AppColors.onlineDot : AppColors.waitingDot,
                        size: 7,
                        pulse: online,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          online
                              ? 'Đang kết nối · ${controller.hostDisplayLabel}'
                              : 'Chờ kết nối · ${controller.hostDisplayLabel}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: online
                                ? AppColors.onlineText
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        online ? 'Live' : 'Standby',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: online
                              ? AppColors.onlineText
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 14),

              const Text(
                'URL backend',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: textCtrl,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  fontFeatures: AppTextStyles.tabular,
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.dns_outlined,
                      size: 16, color: AppColors.textSecondary),
                  hintText: 'http://localhost:5122 hoặc https://...trycloudflare.com',
                  hintStyle: const TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.pageBackground,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: const BorderSide(
                        color: AppColors.primaryBlue, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Nhập Base URL (tự cắt dấu / thừa ở cuối). Hub: ${AppConstants.signalrHubPath}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),

              // Supported presets
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.pageBackground,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mẫu kết nối nhanh',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        EnterpriseButton(
                          label: 'Localhost',
                          icon: Icons.computer_rounded,
                          variant: EnterpriseButtonVariant.secondary,
                          compact: true,
                          onTap: () =>
                              textCtrl.text = 'http://localhost:5122',
                        ),
                        EnterpriseButton(
                          label: 'LAN',
                          icon: Icons.wifi_rounded,
                          variant: EnterpriseButtonVariant.secondary,
                          compact: true,
                          onTap: () => textCtrl.text =
                              'http://${AppConstants.defaultLanHost}:5122',
                        ),
                        EnterpriseButton(
                          label: 'Tunnel',
                          icon: Icons.cloud_outlined,
                          variant: EnterpriseButtonVariant.secondary,
                          compact: true,
                          onTap: () => textCtrl.text =
                              'https://your-tunnel.trycloudflare.com',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Hỗ trợ localhost (vd :5122), IP nội bộ (LAN) và HTTPS Cloudflare Tunnel.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Công tắc Chế độ mô phỏng (Demo)
              Obx(() {
                final isDemo = controller.isMockMode.value;
                return Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDemo
                        ? const Color(0xFFEFF6FF)
                        : AppColors.pageBackground,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: isDemo
                          ? const Color(0xFFBFDBFE)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chế độ mô phỏng (Demo)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Chạy dữ liệu giả lập khi chưa có Backend. Tự tắt khi nhận gói ReceiveTelemetry thật.',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch.adaptive(
                        value: isDemo,
                        activeTrackColor: AppColors.primaryBlue,
                        onChanged: (val) => controller.setDemoMode(val),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 18),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  EnterpriseButton(
                    label: 'Đóng',
                    variant: EnterpriseButtonVariant.secondary,
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: 8),
                  EnterpriseButton(
                    label: 'Lưu & Kết nối',
                    icon: Icons.check_rounded,
                    variant: EnterpriseButtonVariant.primary,
                    onTap: () async {
                      final targetUrl = textCtrl.text
                          .trim()
                          .replaceAll(RegExp(r'/+$'), '');
                      Navigator.of(ctx).pop();
                      await controller.updateServerHost(targetUrl);
                      Get.snackbar(
                        'Cấu hình kết nối',
                        'Đang kết nối SignalR tới ${AppConstants.signalrUrl}',
                        snackPosition: SnackPosition.BOTTOM,
                        backgroundColor: AppColors.tooltipBg,
                        colorText: Colors.white,
                        margin: const EdgeInsets.all(16),
                        duration: const Duration(seconds: 3),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            fontFeatures: AppTextStyles.tabular,
          ),
        ),
      ],
    );
  }

  static Widget _infoChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
          fontFeatures: AppTextStyles.tabular,
        ),
      ),
    );
  }

  static Widget _legendLine(Color color, String label, {required bool dashed}) {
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
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _SnapshotHistoryDialog extends StatefulWidget {
  final DashboardController controller;
  final String? initialSnapshotId;

  const _SnapshotHistoryDialog({
    required this.controller,
    this.initialSnapshotId,
  });

  @override
  State<_SnapshotHistoryDialog> createState() => _SnapshotHistoryDialogState();
}

class _SnapshotHistoryDialogState extends State<_SnapshotHistoryDialog> {
  final ScrollController _timelineScroll = ScrollController();
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    final items = widget.controller.snapshotHistory;
    if (widget.initialSnapshotId != null && items.isNotEmpty) {
      final idx = items.indexWhere((e) => e.id == widget.initialSnapshotId);
      if (idx >= 0) _selectedIndex = idx;
    }
  }

  @override
  void dispose() {
    _timelineScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final bool isWide = screenSize.width >= 900;
    final items = widget.controller.snapshotHistory;
    final bool hasItems = items.isNotEmpty;
    final SnapshotItem? current = hasItems
        ? items[_selectedIndex.clamp(0, items.length - 1)]
        : null;
    final RiskTierInfo? tier =
        current != null ? RiskTierInfo.fromLevel(current.level) : null;

    return Container(
      constraints: BoxConstraints(
        maxWidth: isWide ? 1040 : 680,
        maxHeight: screenSize.height * 0.86,
      ),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.modal),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.modal,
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
                    color: AppColors.subtleSurface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(Icons.photo_library_outlined,
                      size: 18, color: AppColors.textPrimary),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lịch sử snapshot',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        'Chọn một mốc thời gian bên phải để đối chiếu khung hình và trạng thái hệ thống.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                EnterpriseIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Đóng',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Body: 2 cột lớn trên desktop (Trái 62% khung ảnh 16:9, Phải 38% metadata + timeline dọc)
            Flexible(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 62,
                          child: _buildLargeImageViewer(current, tier),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 38,
                          child: _buildRightMetadataAndTimeline(
                            current: current,
                            tier: tier,
                            items: items,
                            maxListHeight: 310,
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildLargeImageViewer(current, tier),
                          const SizedBox(height: 14),
                          _buildRightMetadataAndTimeline(
                            current: current,
                            tier: tier,
                            items: items,
                            maxListHeight: 200,
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Footer
            Row(
              children: [
                Text(
                  '${items.length} mốc snapshot · Múi giờ UTC+7',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontFeatures: AppTextStyles.tabular,
                  ),
                ),
                const Spacer(),
                EnterpriseButton(
                  label: 'Đóng',
                  variant: EnterpriseButtonVariant.secondary,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLargeImageViewer(SnapshotItem? current, RiskTierInfo? tier) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.pageBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildImageContent(current),
            if (current != null && tier != null)
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                    boxShadow: AppShadows.buttonHover,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: tier.accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${DashboardController.formatHms(current.timestamp)}  ·  ${tier.badgeLabel}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: tier.textColor,
                          fontFeatures: AppTextStyles.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightMetadataAndTimeline({
    required SnapshotItem? current,
    required RiskTierInfo? tier,
    required List<SnapshotItem> items,
    required double maxListHeight,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (current != null && tier != null)
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.pageBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _metaField(
                        'Thời gian',
                        '${DashboardController.formatHms(current.timestamp)} · UTC+7',
                      ),
                    ),
                    Expanded(
                      child: _metaField('Nguồn', current.source),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      'Trạng thái:',
                      style: TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tier.bgColor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: tier.borderColor),
                      ),
                      child: Text(
                        tier.badgeLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: tier.textColor,
                        ),
                      ),
                    ),
                  ],
                ),
                if (current.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    current.note,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text(
              'Mốc thời gian',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '${items.length} mục',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontFeatures: AppTextStyles.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Chưa có mốc snapshot nào được lưu.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxListHeight),
            child: Scrollbar(
              controller: _timelineScroll,
              thumbVisibility: true,
              thickness: 4,
              radius: const Radius.circular(6),
              child: ListView.separated(
                controller: _timelineScroll,
                shrinkWrap: true,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final item = items[i];
                  return _SnapshotTimelineCard(
                    item: item,
                    selected: i == _selectedIndex,
                    onTap: () => setState(() => _selectedIndex = i),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _metaField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            fontFeatures: AppTextStyles.tabular,
          ),
        ),
      ],
    );
  }

  Widget _buildImageContent(SnapshotItem? item) {
    if (item != null &&
        item.snapshotBytes != null &&
        item.snapshotBytes!.isNotEmpty) {
      return Image.memory(
        item.snapshotBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }

    final resolvedUrl = AppConstants.resolveSnapshotUrl(item?.snapshotUrl);
    if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
      return Image.network(
        resolvedUrl,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          );
        },
        errorBuilder: (_, __, ___) => _emptyImagePlaceholder(),
      );
    }

    return _emptyImagePlaceholder();
  }

  Widget _emptyImagePlaceholder() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(Icons.image_not_supported_outlined,
                  size: 30, color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            const Text(
              'Chưa có ảnh từ camera/backend',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Chưa nhận được khung hình cho mốc thời gian này.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnapshotTimelineCard extends StatefulWidget {
  final SnapshotItem item;
  final bool selected;
  final VoidCallback onTap;

  const _SnapshotTimelineCard({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SnapshotTimelineCard> createState() => _SnapshotTimelineCardState();
}

class _SnapshotTimelineCardState extends State<_SnapshotTimelineCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final tier = RiskTierInfo.fromLevel(item.level);
    final selected = widget.selected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryBlue.withValues(alpha: 0.06)
                : _hovered
                    ? AppColors.hoverSurface
                    : AppColors.cardBackground,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selected
                  ? AppColors.primaryBlue
                  : _hovered
                      ? AppColors.borderStrong
                      : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3.5,
                  color: selected ? AppColors.primaryBlue : Colors.transparent,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 9),
                    child: Row(
                      children: [
                        // Thumbnail mini preview
                        Container(
                          width: 48,
                          height: 34,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: AppColors.subtleSurface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: item.snapshotBytes != null &&
                                  item.snapshotBytes!.isNotEmpty
                              ? Image.memory(item.snapshotBytes!,
                                  fit: BoxFit.cover)
                              : item.snapshotUrl != null &&
                                      item.snapshotUrl!.isNotEmpty
                                  ? Image.network(
                                      item.snapshotUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.image_outlined,
                                        size: 16,
                                        color: AppColors.textMuted,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.image_outlined,
                                      size: 16,
                                      color: AppColors.textMuted,
                                    ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    DashboardController.formatHms(
                                        item.timestamp),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? AppColors.primaryBlue
                                          : AppColors.textPrimary,
                                      fontFeatures: AppTextStyles.tabular,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: tier.bgColor,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      tier.code,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: tier.textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.source} · ${tier.shortName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
