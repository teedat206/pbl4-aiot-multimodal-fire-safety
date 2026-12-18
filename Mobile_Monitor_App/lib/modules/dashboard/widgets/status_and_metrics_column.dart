import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

class StatusAndMetricsColumn extends StatelessWidget {
  final DashboardController controller;
  final bool fillHeight;
  final VoidCallback onOpenTempModal;
  final VoidCallback onOpenHumidityModal;
  final VoidCallback onOpenGasModal;
  final VoidCallback onOpenVisionModal;

  const StatusAndMetricsColumn({
    super.key,
    required this.controller,
    required this.fillHeight,
    required this.onOpenTempModal,
    required this.onOpenHumidityModal,
    required this.onOpenGasModal,
    required this.onOpenVisionModal,
  });

  @override
  Widget build(BuildContext context) {
    final metricsGrid = _buildMetricsGrid();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStatusCard(),
        const SizedBox(height: 14),
        if (fillHeight) Expanded(child: metricsGrid) else metricsGrid,
      ],
    );
  }

  Widget _buildStatusCard() {
    return Obx(() {
      final hasData = controller.hasData;
      final level = controller.currentAiClass.value;
      final tier = RiskTierInfo.fromLevel(level);
      final bool isElevatedRisk = hasData && level >= 2;
      final bool visionHasHit = hasData && controller.yoloClass.value > 0;
      final Color visionColor = !hasData
          ? AppColors.textSecondary
          : (visionHasHit
              ? const Color(0xFFDC2626)
              : AppColors.onlineText);

      final Color bannerBg = hasData ? tier.bgColor : AppColors.pageBackground;
      final Color bannerBorder = hasData ? tier.borderColor : AppColors.border;
      final Color bannerAccent = hasData ? tier.accentColor : AppColors.textMuted;
      final Color bannerText = hasData ? tier.textColor : AppColors.textPrimary;
      final IconData bannerIcon =
          hasData ? tier.icon : Icons.sensors_off_outlined;
      final String bannerTitle =
          hasData ? tier.bannerTitle : 'Đang chờ tín hiệu từ Backend';
      final String bannerBadge = hasData ? tier.badgeLabel : 'Chờ dữ liệu';

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.border, width: 1),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                const Text(
                  'Trạng thái (Status)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: visionColor.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: visionColor.withValues(alpha: 0.22)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (visionHasHit) ...[
                            PulsingStatusDot(
                                color: visionColor, size: 6, pulse: true),
                            const SizedBox(width: 4),
                          ] else ...[
                            Icon(
                              Icons.remove_red_eye_outlined,
                              size: 12,
                              color: visionColor,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              controller.aiVisionSummaryText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: visionColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Highlight Status Banner với thanh accent dọc bên trái
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: bannerBg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: bannerBorder, width: 1),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 4, color: bannerAccent),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                  border: Border.all(
                                    color:
                                        bannerBorder.withValues(alpha: 0.8),
                                  ),
                                ),
                                child: Icon(bannerIcon,
                                    color: bannerText, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      children: [
                                        if (isElevatedRisk) ...[
                                          PulsingStatusDot(
                                            color: bannerAccent,
                                            size: 6,
                                            pulse: true,
                                          ),
                                          const SizedBox(width: 4),
                                        ],
                                        Text(
                                          'TRẠNG THÁI HIỆN TẠI',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.6,
                                            color: bannerText
                                                .withValues(alpha: 0.78),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 1),
                                    AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      child: Text(
                                        bannerTitle,
                                        key: ValueKey(bannerTitle),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                          color: bannerText,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      controller.statusDetailDescription,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: hasData
                                            ? bannerText.withValues(alpha: 0.88)
                                            : AppColors.textSecondary,
                                        fontFeatures: AppTextStyles.tabular,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: hasData
                                      ? bannerText
                                      : AppColors.subtleSurface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                  border: hasData
                                      ? null
                                      : Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  bannerBadge,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: hasData
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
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
            const SizedBox(height: 10),

            // Thang trạng thái T0–T4 với phân cấp thị giác rõ giữa active và 4 mức trung tính
            const Text(
              'Thang trạng thái 0–4',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: RiskTierInfo.allTiers.map((t) {
                final bool isActive = hasData && t.level == level;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: t.level < 4 ? 6 : 0),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: isActive ? t.bgColor : AppColors.pageBackground,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: isActive ? t.accentColor : AppColors.border,
                        width: isActive ? 1.4 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 3,
                          color: isActive ? t.accentColor : Colors.transparent,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(7, 5, 7, 7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    t.code,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: isActive
                                          ? t.textColor
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (isActive && t.level >= 2)
                                    PulsingStatusDot(
                                      color: t.accentColor,
                                      size: 5,
                                      pulse: true,
                                    )
                                  else if (isActive)
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: t.accentColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t.shortName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: isActive
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isActive
                                      ? AppColors.textPrimary
                                      : AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                t.shortDesc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: isActive
                                      ? t.textColor.withValues(alpha: 0.85)
                                      : AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildMetricsGrid() {
    final row1 = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Obx(() {
            final hasData = controller.hasData;
            final v = controller.temperature.value;
            final threshold = controller.tempThresholdC.value;
            final over = v >= threshold;
            return _MetricSparkCard(
              icon: Icons.thermostat_outlined,
              iconColor: AppColors.tempColor,
              title: 'Nhiệt độ',
              hasData: hasData,
              numericValue: v,
              formatValue: (val) => DashboardController.formatDecimalVi(val),
              unitText: '°C',
              subLabel: !hasData
                  ? 'Đang chờ dữ liệu...'
                  : (over
                      ? 'Vượt mốc ${threshold.toInt()} °C'
                      : 'Trong dải ổn định'),
              subLabelColor: !hasData
                  ? AppColors.textMuted
                  : (over ? AppColors.tempColor : AppColors.onlineText),
              lineColor: AppColors.tempColor,
              spots: controller.tempChartData.toList(),
              onTap: onOpenTempModal,
            );
          }),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Obx(() {
            final hasData = controller.hasData;
            final v = controller.humidity.value;
            final high = v >= 70.0;
            return _MetricSparkCard(
              icon: Icons.water_drop_outlined,
              iconColor: AppColors.humidityColor,
              title: 'Độ ẩm',
              hasData: hasData,
              numericValue: v,
              formatValue: (val) => val.toStringAsFixed(0),
              unitText: '%',
              subLabel: !hasData
                  ? 'Đang chờ dữ liệu...'
                  : (high ? 'Vượt mốc 70%' : 'Trong dải theo dõi'),
              subLabelColor: !hasData
                  ? AppColors.textMuted
                  : (high ? AppColors.tempColor : AppColors.humidityColor),
              lineColor: AppColors.humidityColor,
              spots: controller.humidityChartData.toList(),
              onTap: onOpenHumidityModal,
            );
          }),
        ),
      ],
    );

    final row2 = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Obx(() {
            final hasData = controller.hasData;
            final v = controller.gasLevel.value;
            final threshold = controller.gasThresholdPpm.value;
            final high = v >= threshold;
            return _MetricSparkCard(
              icon: Icons.air_outlined,
              iconColor: AppColors.gasColor,
              title: 'Khí Gas/Khói',
              hasData: hasData,
              numericValue: v,
              formatValue: (val) => val.toStringAsFixed(0),
              unitText: 'ppm',
              subLabel: !hasData
                  ? 'Đang chờ dữ liệu...'
                  : (high
                      ? 'Vượt mốc ${threshold.toInt()} ppm'
                      : 'Dưới mốc ${threshold.toInt()} ppm'),
              subLabelColor: !hasData
                  ? AppColors.textMuted
                  : (high ? const Color(0xFFDC2626) : AppColors.gasColor),
              lineColor: AppColors.gasColor,
              spots: controller.gasChartData.toList(),
              onTap: onOpenGasModal,
            );
          }),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Obx(() {
            final hasData = controller.hasData;
            final yoloCls = controller.yoloClass.value;
            final statusText = controller.yoloClassLabel.value;
            final conf = controller.yoloConf.value;
            return _AiVisionStatusCard(
              hasData: hasData,
              isAlert: hasData && yoloCls > 0,
              yoloClass: yoloCls,
              statusText: hasData ? statusText : '--',
              confidence: conf,
              snapshotCount: controller.snapshotHistory.length,
              onTap: onOpenVisionModal,
            );
          }),
        ),
      ],
    );

    if (fillHeight) {
      return Column(
        children: [
          Expanded(child: row1),
          const SizedBox(height: 12),
          Expanded(child: row2),
        ],
      );
    }

    return Column(
      children: [
        SizedBox(height: 162, child: row1),
        const SizedBox(height: 12),
        SizedBox(height: 162, child: row2),
      ],
    );
  }
}

class _MetricSparkCard extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final bool hasData;
  final double numericValue;
  final String Function(double) formatValue;
  final String unitText;
  final String subLabel;
  final Color subLabelColor;
  final Color lineColor;
  final List<FlSpot> spots;
  final VoidCallback onTap;

  const _MetricSparkCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.hasData,
    required this.numericValue,
    required this.formatValue,
    required this.unitText,
    required this.subLabel,
    required this.subLabelColor,
    required this.lineColor,
    required this.spots,
    required this.onTap,
  });

  @override
  State<_MetricSparkCard> createState() => _MetricSparkCardState();
}

class _MetricSparkCardState extends State<_MetricSparkCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final rawSpots = widget.spots;
    // Chuẩn hóa trục X 0..length-1 để sparkline không bị giật mép phải khi cập nhật
    final spots = List<FlSpot>.generate(
      rawSpots.length,
      (i) => FlSpot(i.toDouble(), rawSpots[i].y),
    );
    final lastIndex = spots.isNotEmpty ? spots.length - 1 : -1;
    final double maxX = spots.length > 1 ? (spots.length - 1).toDouble() : 1.0;

    double minY = 0;
    double maxY = 1;
    if (spots.isNotEmpty) {
      double lo = spots.first.y;
      double hi = spots.first.y;
      for (final s in spots) {
        if (s.y < lo) lo = s.y;
        if (s.y > hi) hi = s.y;
      }
      final double pad = (hi - lo) > 0.01 ? (hi - lo) * 0.18 : 1.0;
      minY = lo - pad;
      maxY = hi + pad;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: _hovered
                    ? widget.lineColor.withValues(alpha: 0.45)
                    : AppColors.border,
                width: 1,
              ),
              boxShadow: _hovered ? AppShadows.cardHover : AppShadows.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row + expand button highlighted on hover
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: widget.iconColor.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child:
                          Icon(widget.icon, size: 14, color: widget.iconColor),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Xem biểu đồ chi tiết',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _hovered
                              ? widget.lineColor.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          Icons.open_in_full_rounded,
                          size: 13,
                          color: _hovered
                              ? widget.lineColor
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Smooth animated numeric figure (hoặc '--' khi đang chờ dữ liệu Live)
                if (!widget.hasData)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Text(
                        '--',
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textMuted,
                          height: 1.0,
                          letterSpacing: -0.5,
                          fontFeatures: AppTextStyles.tabular,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.unitText,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  )
                else
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: widget.numericValue),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    builder: (_, animatedVal, __) => Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          widget.formatValue(animatedVal),
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            height: 1.0,
                            letterSpacing: -0.5,
                            fontFeatures: AppTextStyles.tabular,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          widget.unitText,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 5),
                Text(
                  widget.subLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: widget.subLabelColor,
                  ),
                ),
                const SizedBox(height: 8),

                // Sparkline with soft vertical gradient fill + glowing end dot
                Expanded(
                  child: spots.length >= 2
                      ? LineChart(
                          LineChartData(
                            minX: 0,
                            maxX: maxX,
                            minY: minY,
                            maxY: maxY,
                            clipData: const FlClipData.all(),
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineTouchData: const LineTouchData(enabled: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: spots,
                                isCurved: true,
                                curveSmoothness: 0.25,
                                preventCurveOverShooting: true,
                                color: widget.lineColor,
                                barWidth: _hovered ? 2.3 : 1.9,
                                dotData: FlDotData(
                                  show: true,
                                  checkToShowDot: (spot, barData) =>
                                      barData.spots.indexOf(spot) == lastIndex,
                                  getDotPainter: (_, __, ___, ____) =>
                                      FlDotCirclePainter(
                                    radius: _hovered ? 3.5 : 2.8,
                                    color: widget.lineColor,
                                    strokeWidth: 2,
                                    strokeColor: Colors.white,
                                  ),
                                ),
                                belowBarData: BarAreaData(
                                  show: true,
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      widget.lineColor.withValues(
                                          alpha: _hovered ? 0.22 : 0.14),
                                      widget.lineColor.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          duration: Duration.zero,
                        )
                      : Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: AppColors.border,
                              borderRadius: BorderRadius.circular(2),
                            ),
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

/// Thẻ thứ 4 trong lưới 2×2: AI Vision hiển thị trực tiếp `aiVisionStatus` từ Backend
/// (màu xanh/trung tính khi an toàn, màu đỏ khi phát hiện lửa/khói).
class _AiVisionStatusCard extends StatefulWidget {
  final bool hasData;
  final bool isAlert;
  final int yoloClass;
  final String statusText;
  final double confidence;
  final int snapshotCount;
  final VoidCallback onTap;

  const _AiVisionStatusCard({
    required this.hasData,
    required this.isAlert,
    required this.yoloClass,
    required this.statusText,
    required this.confidence,
    required this.snapshotCount,
    required this.onTap,
  });

  @override
  State<_AiVisionStatusCard> createState() => _AiVisionStatusCardState();
}

class _AiVisionStatusCardState extends State<_AiVisionStatusCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final Color accentColor = !widget.hasData
        ? AppColors.textMuted
        : (widget.isAlert ? const Color(0xFFDC2626) : AppColors.onlineText);
    final Color tintBg = !widget.hasData
        ? AppColors.pageBackground
        : (widget.isAlert ? const Color(0xFFFEF2F2) : AppColors.onlineBg);
    final Color tintBorder = !widget.hasData
        ? AppColors.border
        : (widget.isAlert
            ? const Color(0xFFFCA5A5)
            : const Color(0xFFBBF7D0));

    final String pillLabel = !widget.hasData
        ? 'Chờ kết nối'
        : (widget.isAlert
            ? (widget.yoloClass == 1 ? 'Cảnh báo lửa' : 'Cảnh báo khói')
            : 'An toàn · Camera');

    final String footerHint = !widget.hasData
        ? 'Chưa nhận tín hiệu camera/backend'
        : (widget.isAlert && widget.confidence > 0
            ? 'Độ tin cậy ${(widget.confidence * 100).toStringAsFixed(0)}% · Nhấn xem snapshot'
            : (widget.snapshotCount > 0
                ? '${widget.snapshotCount} ảnh snapshot · Nhấn để xem'
                : 'Giám sát thị giác YOLOv8 realtime'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.isAlert
                  ? const Color(0xFFFFFBFA)
                  : AppColors.cardBackground,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: _hovered
                    ? accentColor.withValues(alpha: 0.55)
                    : (widget.isAlert
                        ? const Color(0xFFFCA5A5)
                        : AppColors.border),
                width: widget.isAlert ? 1.2 : 1,
              ),
              boxShadow: _hovered ? AppShadows.cardHover : AppShadows.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(
                        widget.isAlert
                            ? Icons.local_fire_department_rounded
                            : Icons.videocam_outlined,
                        size: 14,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 7),
                    const Expanded(
                      child: Text(
                        'AI Vision',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Mở lịch sử ảnh snapshot',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _hovered
                              ? accentColor.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          Icons.photo_library_outlined,
                          size: 13,
                          color: _hovered ? accentColor : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Main aiVisionStatus readout
                Text(
                  widget.statusText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.hasData ? 17.5 : 27,
                    fontWeight: FontWeight.w800,
                    color: !widget.hasData
                        ? AppColors.textMuted
                        : (widget.isAlert
                            ? const Color(0xFFB91C1C)
                            : AppColors.textPrimary),
                    height: 1.15,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),

                // Status badge pill
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: tintBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tintBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.isAlert) ...[
                        PulsingStatusDot(
                            color: accentColor, size: 6, pulse: true),
                        const SizedBox(width: 5),
                      ] else ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: accentColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        pillLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ),

                const Spacer(),
                Text(
                  footerHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: widget.isAlert
                        ? const Color(0xFFDC2626)
                        : AppColors.textSecondary,
                    fontFeatures: AppTextStyles.tabular,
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
