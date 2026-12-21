import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../../../services/alert_log_processor.dart';
import '../controllers/dashboard_controller.dart';
import 'dashboard_modals.dart';
import 'enterprise_controls.dart';

/// Biểu đồ tổng hợp (3 đường cảm biến thật: Nhiệt độ, Độ ẩm, Khí Gas/Khói + Trạng thái 0–4)
/// với bộ lọc kênh gạch chân 2px, dải vùng ngưỡng (B2) và crosshair đồng bộ dọc theo trục thời gian.
class CombinedChartCard extends StatefulWidget {
  final DashboardController controller;
  final bool fillHeight;

  const CombinedChartCard({
    super.key,
    required this.controller,
    required this.fillHeight,
  });

  @override
  State<CombinedChartCard> createState() => _CombinedChartCardState();
}

class _CombinedChartCardState extends State<CombinedChartCard> {
  int? _hoveredSpotIndex;

  void _setCrosshair(int? idx) {
    if (_hoveredSpotIndex == idx) return;
    setState(() => _hoveredSpotIndex = idx);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final fillHeight = widget.fillHeight;

    return Obx(() {
      final p = context.palette;
      final reduced = controller.reducedMotion.value ||
          MediaQuery.disableAnimationsOf(context);
      final connected = controller.isConnected.value;
      final showTemp = controller.showTempSeries.value;
      final showHum = controller.showHumiditySeries.value;
      final showGas = controller.showGasSeries.value;
      final showStatus = controller.showStatusSeries.value;
      final isPaused = controller.isChartPaused.value;

      final rawTemps = controller.displayedTempChartData.toList();
      final rawHums = controller.displayedHumidityChartData.toList();
      final rawGas = controller.displayedGasChartData.toList();
      final rawStatus = controller.displayedStatusChartData.toList();
      final timestamps = controller.displayedTimestamps.toList();
      final visibleIncidents = controller.visibleChartIncidents;

      final gasScaleMax = controller.gasThresholdPpm.value >= 1500.0
          ? 2000.0
          : (controller.gasThresholdPpm.value * 1.25).clamp(500.0, 5000.0);

      final tempSpots = List<FlSpot>.generate(
        rawTemps.length,
        (i) => FlSpot(
          i.toDouble(),
          (rawTemps[i].y / 60.0 * 100.0).clamp(0.0, 100.0),
        ),
      );
      final humSpots = List<FlSpot>.generate(
        rawHums.length,
        (i) => FlSpot(i.toDouble(), rawHums[i].y.clamp(0.0, 100.0)),
      );
      final gasSpots = List<FlSpot>.generate(
        rawGas.length,
        (i) => FlSpot(
          i.toDouble(),
          (rawGas[i].y / gasScaleMax * 100.0).clamp(0.0, 100.0),
        ),
      );
      final statusSpots = List<FlSpot>.generate(
        rawStatus.length,
        (i) => FlSpot(i.toDouble(), rawStatus[i].y.clamp(0.0, 4.0)),
      );

      final activeSeriesMeta = <_SeriesMeta>[];
      final normalizedLines = <LineChartBarData>[];

      if (showTemp && tempSpots.isNotEmpty) {
        activeSeriesMeta.add(_SeriesMeta(
          label: 'Nhiệt độ',
          color: AppColors.tempColor,
          rawSpots: rawTemps,
          formatter: (v) => '${DashboardController.formatDecimalVi(v)} °C',
        ));
        normalizedLines.add(_seriesLine(tempSpots, AppColors.tempColor));
      }
      if (showHum && humSpots.isNotEmpty) {
        activeSeriesMeta.add(_SeriesMeta(
          label: 'Độ ẩm',
          color: AppColors.humidityColor,
          rawSpots: rawHums,
          formatter: (v) => '${v.toStringAsFixed(0)}%',
        ));
        normalizedLines.add(_seriesLine(humSpots, AppColors.humidityColor));
      }
      if (showGas && gasSpots.isNotEmpty) {
        activeSeriesMeta.add(_SeriesMeta(
          label: 'Gas/Khói',
          color: AppColors.gasColor,
          rawSpots: rawGas,
          formatter: (v) => '${v.toStringAsFixed(0)} ppm',
        ));
        normalizedLines.add(_seriesLine(gasSpots, AppColors.gasColor));
      }

      final int pointCount = rawTemps.length;
      const double minX = 0;
      final double maxX = pointCount > 1 ? (pointCount - 1).toDouble() : 1.0;

      // Tính vị trí X chính xác cho từng Incident Marker (T2 / T3 / T4) trong cửa sổ hiện tại
      final List<_PositionedIncident> pinnedIncidents = [];
      if (timestamps.length >= 2 && visibleIncidents.isNotEmpty) {
        final totalMs = timestamps.last
            .difference(timestamps.first)
            .inMilliseconds;
        for (final inc in visibleIncidents) {
          final double frac = totalMs > 0
              ? (inc.timestamp.difference(timestamps.first).inMilliseconds /
                      totalMs)
                  .clamp(0.0, 1.0)
              : 1.0;
          pinnedIncidents.add(
            _PositionedIncident(
              record: inc,
              fraction: frac,
              xValue: frac * maxX,
            ),
          );
        }
      }

      final List<VerticalLine> incidentVerticalLines = [
        ...pinnedIncidents.map((m) {
          final tier = RiskTierInfo.fromLevel(m.record.level);
          return VerticalLine(
            x: m.xValue,
            color: tier.accentColor.withValues(alpha: 0.55),
            strokeWidth: 1.15,
            dashArray: [3, 3],
          );
        }),
        if (_hoveredSpotIndex != null &&
            _hoveredSpotIndex! >= 0 &&
            _hoveredSpotIndex! <= maxX)
          VerticalLine(
            x: _hoveredSpotIndex!.toDouble(),
            color: p.textSecondary.withValues(alpha: 0.45),
            strokeWidth: 1.0,
            dashArray: [3, 3],
          ),
      ];

      // B2: Đường ngưỡng & dải vùng màu rất mờ theo đúng ngưỡng đồng bộ từ Backend/Config
      final double tempThrC = controller.tempThresholdC.value;
      final double gasThrPpm = controller.gasThresholdPpm.value;
      final double tempThrPct = (tempThrC / 60.0 * 100.0).clamp(0.0, 100.0);
      final double gasThrPct =
          (gasThrPpm / gasScaleMax * 100.0).clamp(0.0, 100.0);

      final List<HorizontalLine> thresholdHorizontalLines = [
        if (showTemp)
          HorizontalLine(
            y: tempThrPct,
            color: AppColors.tempColor.withValues(alpha: 0.52),
            strokeWidth: 1.0,
            dashArray: [5, 4],
            label: HorizontalLineLabel(
              show: true,
              alignment: Alignment.topLeft,
              padding: const EdgeInsets.only(left: 4, bottom: 1),
              style: AppTextStyles.sans(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: AppColors.tempColor.withValues(alpha: 0.88),
                tabularFigures: true,
              ),
              labelResolver: (_) => 'Nhiệt ≥ ${tempThrC.toInt()} °C',
            ),
          ),
        if (showGas)
          HorizontalLine(
            y: gasThrPct,
            color: AppColors.gasColor.withValues(alpha: 0.52),
            strokeWidth: 1.0,
            dashArray: [5, 4],
            label: HorizontalLineLabel(
              show: true,
              alignment: Alignment.topRight,
              padding: const EdgeInsets.only(right: 4, bottom: 1),
              style: AppTextStyles.sans(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: AppColors.gasColor.withValues(alpha: 0.88),
                tabularFigures: true,
              ),
              labelResolver: (_) => 'Gas ≥ ${gasThrPpm.toInt()} ppm',
            ),
          ),
      ];

      final double bandAlpha = p.isDark ? 0.055 : 0.045;
      final List<HorizontalRangeAnnotation> thresholdBands = [
        if (showTemp && tempThrPct < 100.0)
          HorizontalRangeAnnotation(
            y1: tempThrPct,
            y2: 100.0,
            color: AppColors.tempColor.withValues(alpha: bandAlpha),
          ),
        if (showGas && gasThrPct < 100.0)
          HorizontalRangeAnnotation(
            y1: gasThrPct,
            y2: 100.0,
            color: AppColors.gasColor.withValues(alpha: bandAlpha),
          ),
      ];

      final Widget normalizedChart = RepaintBoundary(
        child: MouseRegion(
          onExit: (_) => _setCrosshair(null),
          child: LineChart(
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: 0,
              maxY: 100,
              clipData: const FlClipData.all(),
              rangeAnnotations: RangeAnnotations(
                horizontalRangeAnnotations: thresholdBands,
              ),
              lineTouchData: LineTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchCallback: (event, response) {
                  if (event is FlPointerExitEvent ||
                      event is FlPanEndEvent ||
                      response == null ||
                      response.lineBarSpots == null ||
                      response.lineBarSpots!.isEmpty) {
                    if (event is FlPointerExitEvent) _setCrosshair(null);
                    return;
                  }
                  _setCrosshair(response.lineBarSpots!.first.spotIndex);
                },
              getTouchedSpotIndicator: (barData, spotIndexes) => spotIndexes
                  .map(
                    (_) => TouchedSpotIndicatorData(
                      FlLine(
                        color: p.textMuted.withValues(alpha: 0.5),
                        strokeWidth: 1,
                        dashArray: [3, 3],
                      ),
                      FlDotData(
                        show: true,
                        getDotPainter: (spot, _, bar, __) => FlDotCirclePainter(
                          radius: 3.5,
                          color: bar.color ?? p.accent,
                          strokeWidth: 2,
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
                tooltipPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                tooltipBorder: BorderSide(color: p.tooltipBorder, width: 0.9),
                maxContentWidth: 210,
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItems: (touchedSpots) {
                  return List.generate(touchedSpots.length, (i) {
                    final ts = touchedSpots[i];
                    if (ts.barIndex < 0 ||
                        ts.barIndex >= activeSeriesMeta.length) {
                      return null;
                    }
                    final meta = activeSeriesMeta[ts.barIndex];
                    final idx = ts.spotIndex;
                    final rawVal = (idx >= 0 && idx < meta.rawSpots.length)
                        ? meta.rawSpots[idx].y
                        : ts.y;
                    final timePrefix = (i == 0 &&
                            idx >= 0 &&
                            idx < timestamps.length)
                        ? '${DashboardController.formatHms(timestamps[idx])}\n'
                        : '';
                    return LineTooltipItem(
                      timePrefix,
                      AppTextStyles.mono(
                        color: const Color(0xFF9CA3AF),
                        fontSize: 9.5,
                        height: 1.25,
                      ),
                      textAlign: TextAlign.left,
                      children: [
                        TextSpan(
                          text: '${meta.label}: ',
                          style: AppTextStyles.sans(
                            color: meta.color,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                        TextSpan(
                          text: meta.formatter(rawVal),
                          style: AppTextStyles.numeric(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                      ],
                    );
                  });
                },
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 25,
              getDrawingHorizontalLine: (_) => FlLine(
                color: p.chartGrid,
                strokeWidth: 0.7,
              ),
            ),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 25,
                  reservedSize: 30,
                  getTitlesWidget: (v, _) => Text(
                    '${v.toInt()}',
                    style: AppTextStyles.numeric(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w400,
                      color: p.textMuted,
                    ),
                  ),
                ),
              ),
              bottomTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            borderData: FlBorderData(show: false),
            extraLinesData: ExtraLinesData(
              horizontalLines: thresholdHorizontalLines,
              verticalLines: incidentVerticalLines,
            ),
            lineBarsData: normalizedLines,
          ),
          duration: Duration.zero,
        ),
      ),
      );

      final Widget statusChart = RepaintBoundary(
        child: MouseRegion(
          onExit: (_) => _setCrosshair(null),
          child: LineChart(
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: 0,
              maxY: 4,
              clipData: const FlClipData.all(),
              lineTouchData: LineTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchCallback: (event, response) {
                  if (event is FlPointerExitEvent ||
                      event is FlPanEndEvent ||
                      response == null ||
                      response.lineBarSpots == null ||
                      response.lineBarSpots!.isEmpty) {
                    if (event is FlPointerExitEvent) _setCrosshair(null);
                    return;
                  }
                  _setCrosshair(response.lineBarSpots!.first.spotIndex);
                },
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => p.tooltipBg,
                tooltipRoundedRadius: 8,
                tooltipMargin: 10,
                tooltipPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                tooltipBorder: BorderSide(color: p.tooltipBorder, width: 0.9),
                maxContentWidth: 190,
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItems: (touchedSpots) => touchedSpots.map((ts) {
                  final idx = ts.spotIndex;
                  final tier = RiskTierInfo.fromLevel(ts.y.round());
                  final timeStr = (idx >= 0 && idx < timestamps.length)
                      ? DashboardController.formatHms(timestamps[idx])
                      : '--:--:--';
                  return LineTooltipItem(
                    '$timeStr · ',
                    AppTextStyles.mono(
                      color: const Color(0xFF9CA3AF),
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                    children: [
                      TextSpan(
                        text: '${tier.code} ',
                        style: AppTextStyles.mono(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                        text: tier.shortName,
                        style: AppTextStyles.sans(
                          color: Colors.white,
                          fontSize: 10.5,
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
              horizontalInterval: 1,
              getDrawingHorizontalLine: (_) => FlLine(
                color: p.chartGrid,
                strokeWidth: 0.6,
              ),
            ),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 30,
                  getTitlesWidget: (v, _) => Text(
                    'T${v.toInt()}',
                    style: AppTextStyles.mono(
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 19,
                  interval: (maxX / 5).clamp(1.0, 100.0),
                  getTitlesWidget: (v, meta) {
                    final idx = v.round();
                    if (idx < 0 || idx >= timestamps.length) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 4,
                      fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                      child: Text(
                        controller.formatAxisTime(
                          timestamps[idx],
                          useSeconds: timestamps.length < 2 ||
                              timestamps.last
                                      .difference(timestamps.first)
                                      .inSeconds
                                      .abs() <=
                                  180,
                        ),
                        style: AppTextStyles.mono(
                          fontSize: 9.5,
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
            extraLinesData: ExtraLinesData(
              verticalLines: incidentVerticalLines,
            ),
            lineBarsData: [
              if (showStatus && statusSpots.isNotEmpty)
                LineChartBarData(
                  spots: statusSpots,
                  isStepLineChart: true,
                  color: AppColors.statusSeriesColor,
                  barWidth: 2,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.statusSeriesColor.withValues(alpha: 0.16),
                        AppColors.statusSeriesColor.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
      );

      return ExecutiveCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        reducedMotion: reduced,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header + Segmented Control (zero pastel pills!)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Biểu đồ tổng hợp',
                        style: AppTextStyles.cardTitle(color: p.textPrimary),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Chuẩn hóa % dải đo · 0–60 °C · 0–100% RH · 0–${gasScaleMax.toInt()} ppm',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle(
                          fontSize: 11,
                          color: p.textSecondary,
                          tabularFigures: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isPaused) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.tier1Heat.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: AppColors.tier1Heat.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Text(
                      'TẠM DỪNG',
                      style: AppTextStyles.sans(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: p.isDark
                            ? AppColors.tier1Heat
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  controller.displayedChartWindowBadgeText,
                  style: AppTextStyles.subtitle(
                    fontSize: 11,
                    color: p.textMuted,
                    tabularFigures: true,
                  ),
                ),
                const SizedBox(width: 8),
                EnterpriseButton(
                  label: isPaused ? 'Tiếp tục' : 'Tạm dừng',
                  icon: isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  variant: isPaused
                      ? EnterpriseButtonVariant.accentTint
                      : EnterpriseButtonVariant.secondary,
                  accentColor: isPaused ? AppColors.tier1Heat : null,
                  isActive: isPaused,
                  compact: true,
                  tooltip: isPaused
                      ? 'Tiếp tục cập nhật trực tiếp (Space)'
                      : 'Tạm dừng biểu đồ để soi sự cố (Space)',
                  reducedMotion: reduced,
                  onTap: timestamps.isEmpty ? null : controller.toggleChartPause,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Segmented Control / Flat Tab bar with hairline divider & 2px indicator
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.divider, width: 1)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    SegmentedChannelTab(
                      label: 'Nhiệt độ',
                      color: AppColors.tempColor,
                      selected: showTemp,
                      reducedMotion: reduced,
                      onTap: () => controller.showTempSeries.toggle(),
                    ),
                    SegmentedChannelTab(
                      label: 'Độ ẩm',
                      color: AppColors.humidityColor,
                      selected: showHum,
                      reducedMotion: reduced,
                      onTap: () => controller.showHumiditySeries.toggle(),
                    ),
                    SegmentedChannelTab(
                      label: 'Gas / Khói',
                      color: AppColors.gasColor,
                      selected: showGas,
                      reducedMotion: reduced,
                      onTap: () => controller.showGasSeries.toggle(),
                    ),
                    SegmentedChannelTab(
                      label: 'Trạng thái',
                      color: AppColors.statusSeriesColor,
                      selected: showStatus,
                      reducedMotion: reduced,
                      onTap: () => controller.showStatusSeries.toggle(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            if (timestamps.isEmpty) ...[
              if (fillHeight)
                Expanded(
                  child: _buildEmptyOrWaitingChart(
                    context,
                    connected: connected,
                    reduced: reduced,
                  ),
                )
              else
                SizedBox(
                  height: 200,
                  child: _buildEmptyOrWaitingChart(
                    context,
                    connected: connected,
                    reduced: reduced,
                  ),
                ),
            ] else ...[
              if (pinnedIncidents.isNotEmpty) ...[
                _IncidentMarkerRail(
                  markers: pinnedIncidents,
                  leftAxisInset: 30,
                  reducedMotion: reduced,
                  onTapMarker: (rec) => DashboardModals.showIncidentEvidenceModal(
                    context,
                    controller: controller,
                    incident: rec,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (fillHeight)
                Expanded(flex: 62, child: normalizedChart)
              else
                SizedBox(height: 148, child: normalizedChart),
              const SizedBox(height: 8),
              if (fillHeight)
                Expanded(flex: 38, child: statusChart)
              else
                SizedBox(height: 86, child: statusChart),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildEmptyOrWaitingChart(
    BuildContext context, {
    required bool connected,
    required bool reduced,
  }) {
    final p = context.palette;
    if (connected) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.subtleSurface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: p.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ShimmerBox(height: 12, radius: 5, reducedMotion: reduced),
            const SizedBox(height: 10),
            ShimmerBox(height: 12, radius: 5, reducedMotion: reduced),
            const SizedBox(height: 12),
            Text(
              'Đã kết nối Backend — đang chờ gói telemetry đầu tiên (UTC+7)',
              style: AppTextStyles.subtitle(fontSize: 11.5, color: p.textSecondary),
            ),
          ],
        ),
      );
    }

    // C4: Empty state tối giản khi chưa kết nối (không shimmer vô tận)
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.subtleSurface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: p.border),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.show_chart_rounded, size: 28, color: p.textMuted),
            const SizedBox(height: 8),
            Text(
              'Chưa có dữ liệu biểu đồ thời gian thực',
              style: AppTextStyles.sans(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Kết nối Backend hoặc bật chế độ Demo để theo dõi biến thiên cảm biến.',
              textAlign: TextAlign.center,
              style: AppTextStyles.subtitle(
                fontSize: 11,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  LineChartBarData _seriesLine(List<FlSpot> spots, Color color) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.25,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 2.0,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.10),
            color.withValues(alpha: 0.0),
          ],
        ),
      ),
    );
  }
}

class _PositionedIncident {
  final IncidentRecord record;
  final double fraction;
  final double xValue;

  const _PositionedIncident({
    required this.record,
    required this.fraction,
    required this.xValue,
  });
}

/// Dải đánh dấu sự cố (`T2`, `T3`, `T4`) gắn chính xác theo trục thời gian ngay đỉnh biểu đồ.
/// Click vào bất kỳ marker nào sẽ mở Evidence Modal với bối cảnh cảm biến & ảnh snapshot.
class _IncidentMarkerRail extends StatelessWidget {
  final List<_PositionedIncident> markers;
  final double leftAxisInset;
  final bool reducedMotion;
  final void Function(IncidentRecord record) onTapMarker;

  const _IncidentMarkerRail({
    required this.markers,
    required this.leftAxisInset,
    required this.reducedMotion,
    required this.onTapMarker,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 22,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double plotWidth =
              (constraints.maxWidth - leftAxisInset).clamp(40.0, 4000.0);
          const double tagWidth = 34.0;
          double lastRight = -100.0;

          final children = <Widget>[
            Positioned(
              left: 0,
              top: 4,
              child: Text(
                'SỰ CỐ',
                style: AppTextStyles.sans(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: p.textMuted,
                ),
              ),
            ),
          ];

          for (final m in markers) {
            final double idealLeft =
                leftAxisInset + m.fraction * plotWidth - (tagWidth / 2);
            double placedLeft = idealLeft.clamp(
              leftAxisInset,
              constraints.maxWidth - tagWidth,
            );
            if (placedLeft < lastRight + 3) {
              placedLeft = (lastRight + 3).clamp(
                leftAxisInset,
                constraints.maxWidth - tagWidth,
              );
            }
            lastRight = placedLeft + tagWidth;

            final tier = RiskTierInfo.fromLevel(m.record.level);
            final timeStr = DashboardController.formatHms(m.record.timestamp);

            children.add(
              Positioned(
                left: placedLeft,
                top: 0,
                child: _IncidentMarkerPin(
                  code: tier.code,
                  color: tier.accentColor,
                  tooltip:
                      '$timeStr · ${tier.badgeLabel}\nNhấn để soi bối cảnh & ảnh sự cố',
                  reducedMotion: reducedMotion,
                  onTap: () => onTapMarker(m.record),
                ),
              ),
            );
          }

          return Stack(clipBehavior: Clip.none, children: children);
        },
      ),
    );
  }
}

class _IncidentMarkerPin extends StatefulWidget {
  final String code;
  final Color color;
  final String tooltip;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _IncidentMarkerPin({
    required this.code,
    required this.color,
    required this.tooltip,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_IncidentMarkerPin> createState() => _IncidentMarkerPinState();
}

class _IncidentMarkerPinState extends State<_IncidentMarkerPin> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: widget.reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 120),
            width: 34,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered
                  ? widget.color
                  : widget.color.withValues(alpha: p.isDark ? 0.22 : 0.16),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: widget.color.withValues(alpha: _hovered ? 1.0 : 0.72),
                width: 1,
              ),
              boxShadow: _hovered
                  ? [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.45),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              widget.code,
              style: AppTextStyles.mono(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _hovered
                    ? Colors.white
                    : (p.isDark ? widget.color : const Color(0xFF0F172A)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Panel phải: Nhật ký cảnh báo thời gian thực (tối đa 50 mục + ghim giữ cố định)
/// - A4: Lọc theo cấp độ T0–T4 (gạch chân 2px, không chấm tròn), nguồn, khoảng giờ & tìm kiếm từ khóa
/// - B5: Ghim / bỏ ghim sự kiện quan trọng lên đầu + gộp trùng theo phút (`×N`) bung/thu gọn
/// - C4: Empty state tối giản khi chưa kết nối Backend
class AlertLogsPanel extends StatefulWidget {
  final DashboardController controller;
  final bool fillHeight;
  final VoidCallback onOpenSnapshotTab;
  final void Function(DashboardEventItem event) onOpenEventSnapshot;

  const AlertLogsPanel({
    super.key,
    required this.controller,
    required this.fillHeight,
    required this.onOpenSnapshotTab,
    required this.onOpenEventSnapshot,
  });

  @override
  State<AlertLogsPanel> createState() => _AlertLogsPanelState();
}

class _AlertLogsPanelState extends State<AlertLogsPanel> {
  final ScrollController _scrollCtrl = ScrollController();
  late final TextEditingController _searchCtrl;
  int _hoveredIndex = -1;

  @override
  void initState() {
    super.initState();
    _searchCtrl =
        TextEditingController(text: widget.controller.alertSearchQuery.value);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _setHover(int index) {
    if (_hoveredIndex == index) return;
    setState(() => _hoveredIndex = index);
  }

  void _clearAllFilters() {
    _searchCtrl.clear();
    widget.controller.clearAlertFilters();
  }

  String _timeRangeLabel(AlertTimeRangeFilter range) {
    switch (range) {
      case AlertTimeRangeFilter.all:
        return 'Mọi lúc';
      case AlertTimeRangeFilter.last5m:
        return '5 phút';
      case AlertTimeRangeFilter.last15m:
        return '15 phút';
      case AlertTimeRangeFilter.last60m:
        return '60 phút';
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Obx(() {
      final p = context.palette;
      final groupedLogs = controller.filteredGroupedAlertLogs;
      final filteredCount = controller.filteredAlertEventCount;
      final totalCount = controller.totalStoredAlertCount;
      final hasFilters = controller.hasActiveAlertFilters;
      final levelFilter = controller.alertLevelFilter.value;
      final sourceFilter = controller.alertSourceFilter.value;
      final timeFilter = controller.alertTimeRangeFilter.value;
      final expandedKeys = controller.expandedGroupKeys;
      final highlightId = controller.latestAlertHighlightId.value;
      final reduced = controller.reducedMotion.value ||
          MediaQuery.disableAnimationsOf(context);
      final hasData = controller.hasData;
      final connected = controller.isConnected.value;

      Widget listContent;
      if (!hasData && totalCount == 0) {
        listContent = connected
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: List.generate(
                    3,
                    (i) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ShimmerBox(
                        height: 52,
                        radius: 10,
                        reducedMotion: reduced,
                      ),
                    ),
                  ),
                ),
              )
            : Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_none_rounded,
                          size: 26, color: p.textMuted),
                      const SizedBox(height: 8),
                      Text(
                        'Chưa có sự kiện cảnh báo',
                        style: AppTextStyles.sans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Nhật ký sẽ tự cập nhật khi kết nối Backend hoặc bật chế độ Demo.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.subtitle(
                          fontSize: 11,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
      } else if (groupedLogs.isEmpty) {
        listContent = Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasFilters
                      ? Icons.filter_alt_off_outlined
                      : Icons.history_rounded,
                  size: 26,
                  color: p.textMuted,
                ),
                const SizedBox(height: 8),
                Text(
                  hasFilters
                      ? 'Không có sự kiện khớp bộ lọc hiện tại.'
                      : 'Chưa có sự kiện cảnh báo nào.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.sans(
                    fontSize: 12,
                    color: p.textSecondary,
                  ),
                ),
                if (hasFilters) ...[
                  const SizedBox(height: 10),
                  EnterpriseButton(
                    label: 'Xóa lọc',
                    icon: Icons.close_rounded,
                    variant: EnterpriseButtonVariant.secondary,
                    compact: true,
                    reducedMotion: reduced,
                    onTap: _clearAllFilters,
                  ),
                ],
              ],
            ),
          ),
        );
      } else {
        listContent = MouseRegion(
          onExit: (_) => _setHover(-1),
          child: Scrollbar(
            controller: _scrollCtrl,
            thumbVisibility: true,
            thickness: 4,
            radius: const Radius.circular(6),
            child: ListView.separated(
              controller: _scrollCtrl,
              shrinkWrap: !widget.fillHeight,
              physics: widget.fillHeight
                  ? const AlwaysScrollableScrollPhysics()
                  : const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(right: 6),
              itemCount: groupedLogs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final group = groupedLogs[idx];
                final ev = group.primary;
                final isExpanded = expandedKeys.contains(group.groupKey);
                return _AlertLogTile(
                  key: ValueKey(group.groupKey),
                  group: group,
                  isHovered: _hoveredIndex == idx,
                  isExpanded: isExpanded,
                  isNewlyAdded:
                      !group.isPinned && ev.id == highlightId && idx == 0,
                  reducedMotion: reduced,
                  onHoverEnter: () => _setHover(idx),
                  onTogglePin: (item) => controller.togglePinEvent(item),
                  onToggleExpand: () =>
                      controller.toggleGroupExpanded(group.groupKey),
                  onOpenSnapshot: (item) => widget.onOpenEventSnapshot(item),
                );
              },
            ),
          ),
        );
      }

      return ExecutiveCard(
        padding: const EdgeInsets.all(15),
        reducedMotion: reduced,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Pinned Header
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nhật ký cảnh báo',
                        style: AppTextStyles.cardTitle(color: p.textPrimary),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Mới nhất ở trên · tối đa ${DashboardController.maxEventHistory} sự kiện',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle(
                          fontSize: 10.5,
                          color: p.textSecondary,
                          tabularFigures: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    hasFilters ? '$filteredCount / $totalCount' : '$totalCount',
                    style: AppTextStyles.numeric(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                EnterpriseIconButton(
                  icon: Icons.photo_library_outlined,
                  tooltip: 'Lịch sử Snapshot',
                  size: 28,
                  reducedMotion: reduced,
                  onTap: widget.onOpenSnapshotTab,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // A4: Lọc cấp độ T0–T4 (chỉ dùng chữ sáng + gạch chân 2px, KHÔNG chấm tròn)
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.divider, width: 1)),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _UnderlineFilterTab(
                      label: 'Tất cả',
                      selected: levelFilter == null,
                      accentColor: p.accent,
                      reducedMotion: reduced,
                      onTap: () => controller.setAlertLevelFilter(null),
                    ),
                    for (final tier in RiskTierInfo.allTiers)
                      _UnderlineFilterTab(
                        label: tier.code,
                        selected: levelFilter == tier.level,
                        accentColor: tier.accentColor,
                        isMono: true,
                        reducedMotion: reduced,
                        onTap: () => controller.setAlertLevelFilter(tier.level),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // A4: Nguồn + Khoảng giờ (gọn, không rối khung)
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _CompactFilterChip(
                          label: 'Tất cả',
                          selected: sourceFilter == AlertSourceFilter.all,
                          reducedMotion: reduced,
                          onTap: () => controller
                              .setAlertSourceFilter(AlertSourceFilter.all),
                        ),
                        const SizedBox(width: 4),
                        _CompactFilterChip(
                          label: 'Cảm biến',
                          selected: sourceFilter == AlertSourceFilter.sensor,
                          reducedMotion: reduced,
                          onTap: () => controller
                              .setAlertSourceFilter(AlertSourceFilter.sensor),
                        ),
                        const SizedBox(width: 4),
                        _CompactFilterChip(
                          label: 'AI Vision',
                          selected: sourceFilter == AlertSourceFilter.aiVision,
                          reducedMotion: reduced,
                          onTap: () => controller
                              .setAlertSourceFilter(AlertSourceFilter.aiVision),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<AlertTimeRangeFilter>(
                  tooltip: 'Lọc theo khoảng thời gian',
                  initialValue: timeFilter,
                  color: p.surfaceBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    side: BorderSide(color: p.borderHover),
                  ),
                  onSelected: controller.setAlertTimeRangeFilter,
                  itemBuilder: (_) => [
                    for (final r in AlertTimeRangeFilter.values)
                      PopupMenuItem(
                        value: r,
                        height: 34,
                        child: Text(
                          _timeRangeLabel(r),
                          style: AppTextStyles.sans(
                            fontSize: 11.5,
                            fontWeight: r == timeFilter
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: r == timeFilter ? p.accent : p.textPrimary,
                          ),
                        ),
                      ),
                  ],
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: timeFilter != AlertTimeRangeFilter.all
                            ? p.accent.withValues(alpha: 0.12)
                            : p.subtleSurface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: timeFilter != AlertTimeRangeFilter.all
                              ? p.accent.withValues(alpha: 0.45)
                              : p.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_outlined,
                            size: 12,
                            color: timeFilter != AlertTimeRangeFilter.all
                                ? p.accent
                                : p.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _timeRangeLabel(timeFilter),
                            style: AppTextStyles.sans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: timeFilter != AlertTimeRangeFilter.all
                                  ? p.accent
                                  : p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),

            // A4: Ô tìm kiếm từ khóa gọn gàng
            SizedBox(
              height: 30,
              child: TextField(
                controller: _searchCtrl,
                onChanged: controller.setAlertSearchQuery,
                style: AppTextStyles.sans(
                  fontSize: 11.5,
                  color: p.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Tìm từ khóa (nhiệt, gas, lửa…)',
                  hintStyle: AppTextStyles.subtitle(
                    fontSize: 11,
                    color: p.textMuted,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 14,
                    color: p.textMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 30),
                  suffixIcon: controller.alertSearchQuery.value.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            controller.setAlertSearchQuery('');
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: Icon(
                              Icons.close_rounded,
                              size: 13.5,
                              color: p.textSecondary,
                            ),
                          ),
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(minWidth: 28),
                  filled: true,
                  fillColor: p.subtleSurface,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: BorderSide(color: p.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: BorderSide(color: p.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: BorderSide(color: p.accent, width: 1.2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Divider(height: 1, color: p.divider),
            const SizedBox(height: 9),

            if (widget.fillHeight)
              Expanded(child: listContent)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: listContent,
              ),
          ],
        ),
      );
    });
  }
}

/// Tab lọc phẳng có gạch chân 2px (không chấm tròn) dùng cho T0–T4 trên Nhật ký cảnh báo.
class _UnderlineFilterTab extends StatefulWidget {
  final String label;
  final bool selected;
  final Color accentColor;
  final bool isMono;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _UnderlineFilterTab({
    required this.label,
    required this.selected,
    required this.accentColor,
    this.isMono = false,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_UnderlineFilterTab> createState() => _UnderlineFilterTabState();
}

class _UnderlineFilterTabState extends State<_UnderlineFilterTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dur = widget.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: widget.isMono
                    ? AppTextStyles.mono(
                        fontSize: 10.5,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w500,
                        color: widget.selected
                            ? p.textPrimary
                            : (_hovered ? p.textPrimary : p.textMuted),
                      )
                    : AppTextStyles.sans(
                        fontSize: 11,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w500,
                        color: widget.selected
                            ? p.textPrimary
                            : (_hovered ? p.textPrimary : p.textSecondary),
                      ),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: dur,
                curve: Curves.easeOutCubic,
                height: 2,
                width: widget.selected ? 24 : 0,
                decoration: BoxDecoration(
                  color:
                      widget.selected ? widget.accentColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactFilterChip extends StatefulWidget {
  final String label;
  final bool selected;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _CompactFilterChip({
    required this.label,
    required this.selected,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_CompactFilterChip> createState() => _CompactFilterChipState();
}

class _CompactFilterChipState extends State<_CompactFilterChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accent.withValues(alpha: 0.14)
                : (_hovered ? p.hoverSurface : p.subtleSurface),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: widget.selected
                  ? p.accent.withValues(alpha: 0.45)
                  : p.border,
            ),
          ),
          child: Text(
            widget.label,
            style: AppTextStyles.sans(
              fontSize: 10.5,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: widget.selected ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertLogTile extends StatefulWidget {
  final GroupedAlertLog group;
  final bool isHovered;
  final bool isExpanded;
  final bool isNewlyAdded;
  final bool reducedMotion;
  final VoidCallback onHoverEnter;
  final void Function(DashboardEventItem item) onTogglePin;
  final VoidCallback onToggleExpand;
  final void Function(DashboardEventItem item) onOpenSnapshot;

  const _AlertLogTile({
    super.key,
    required this.group,
    required this.isHovered,
    required this.isExpanded,
    required this.isNewlyAdded,
    required this.reducedMotion,
    required this.onHoverEnter,
    required this.onTogglePin,
    required this.onToggleExpand,
    required this.onOpenSnapshot,
  });

  @override
  State<_AlertLogTile> createState() => _AlertLogTileState();
}

class _AlertLogTileState extends State<_AlertLogTile>
    with SingleTickerProviderStateMixin {
  AnimationController? _flashCtrl;

  @override
  void initState() {
    super.initState();
    if (widget.isNewlyAdded && !widget.reducedMotion) {
      _flashCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      )..forward();
    }
  }

  @override
  void dispose() {
    _flashCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final group = widget.group;
    final ev = group.primary;
    final tier = RiskTierInfo.fromLevel(ev.level);
    final bool canView = ev.level > 0 && ev.canViewSnapshot;
    final bool isGroup = group.isGroup;
    final bool isPinned = group.isPinned;

    Widget buildRow(double flashProgress) {
      final double flashAlpha = _flashCtrl == null
          ? 0.0
          : (1.0 - Curves.easeOut.transform(flashProgress)) *
              (p.isDark ? 0.20 : 0.16);

      final Color baseBg = isPinned
          ? Color.alphaBlend(
              p.accent.withValues(alpha: p.isDark ? 0.09 : 0.06),
              widget.isHovered ? p.hoverSurface : p.subtleSurface,
            )
          : (widget.isHovered
              ? p.hoverSurface
              : p.subtleSurface.withValues(alpha: p.isDark ? 0.55 : 0.65));

      final Color effectiveBg = flashAlpha > 0.005
          ? Color.alphaBlend(
              tier.accentColor.withValues(alpha: flashAlpha),
              baseBg,
            )
          : baseBg;

      return AnimatedContainer(
        duration: widget.reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: effectiveBg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: flashAlpha > 0.02
                ? tier.accentColor.withValues(alpha: 0.5)
                : (isPinned
                    ? p.accent.withValues(alpha: 0.45)
                    : (widget.isHovered ? p.borderHover : p.border)),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  DashboardController.formatHms(ev.timestamp),
                  style: AppTextStyles.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: tier.bgFor(p),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: tier.borderFor(p)),
                      ),
                      child: Text(
                        tier.badgeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: tier.textFor(p),
                          tabularFigures: true,
                        ),
                      ),
                    ),
                  ),
                ),
                // B5: Badge gộp theo phút (`×N`)
                if (isGroup) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
                    decoration: BoxDecoration(
                      color: p.hoverSurface,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: p.borderHover),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '×${group.count}',
                          style: AppTextStyles.numeric(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          widget.isExpanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 12,
                          color: p.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ],
                if (canView) ...[
                  const SizedBox(width: 5),
                  EnterpriseButton(
                    label: 'Xem ảnh',
                    icon: Icons.image_outlined,
                    variant: EnterpriseButtonVariant.accentTint,
                    accentColor: tier.accentColor,
                    compact: true,
                    reducedMotion: widget.reducedMotion,
                    onTap: () => widget.onOpenSnapshot(ev),
                  ),
                ],
                // B5: Nút Ghim / Bỏ ghim
                if (isPinned || widget.isHovered) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: isPinned ? 'Bỏ ghim sự kiện' : 'Ghim lên đầu',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => widget.onTogglePin(ev),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            size: 13.5,
                            color: isPinned ? p.accent : p.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 5),
            Text(
              ev.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.sans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.textPrimary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ev.source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.subtitle(
                      fontSize: 10.5,
                      color: p.textMuted,
                    ),
                  ),
                ),
                if (isPinned)
                  Text(
                    'Đã ghim',
                    style: AppTextStyles.sans(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
              ],
            ),

            // B5: Bung danh sách chi tiết bên trong nhóm gộp theo phút
            if (isGroup)
              AnimatedSize(
                duration: widget.reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: widget.isExpanded
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: p.pageBg.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: p.divider),
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < group.items.length; i++) ...[
                                _ExpandedGroupEntryRow(
                                  item: group.items[i],
                                  onPin: () =>
                                      widget.onTogglePin(group.items[i]),
                                  onOpenSnapshot: group.items[i].level > 0 &&
                                          group.items[i].canViewSnapshot
                                      ? () => widget
                                          .onOpenSnapshot(group.items[i])
                                      : null,
                                ),
                                if (i < group.items.length - 1)
                                  Divider(height: 8, color: p.divider),
                              ],
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      );
    }

    Widget tile = _flashCtrl != null
        ? RepaintBoundary(
            child: AnimatedBuilder(
              animation: _flashCtrl!,
              builder: (_, __) {
                final slide = (1.0 -
                    Curves.easeOutCubic.transform(
                      (_flashCtrl!.value * 3.0).clamp(0.0, 1.0),
                    ));
                return Transform.translate(
                  offset: Offset(0, -8.0 * slide),
                  child: buildRow(_flashCtrl!.value),
                );
              },
            ),
          )
        : buildRow(1.0);

    final bool clickable = isGroup || canView;
    return MouseRegion(
      cursor: clickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => widget.onHoverEnter(),
      child: GestureDetector(
        onTap: isGroup
            ? widget.onToggleExpand
            : (canView ? () => widget.onOpenSnapshot(ev) : null),
        behavior: HitTestBehavior.opaque,
        child: tile,
      ),
    );
  }
}

class _ExpandedGroupEntryRow extends StatelessWidget {
  final DashboardEventItem item;
  final VoidCallback onPin;
  final VoidCallback? onOpenSnapshot;

  const _ExpandedGroupEntryRow({
    required this.item,
    required this.onPin,
    this.onOpenSnapshot,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Text(
          DashboardController.formatHms(item.timestamp),
          style: AppTextStyles.mono(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: p.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.sans(
              fontSize: 11,
              color: p.textPrimary,
            ),
          ),
        ),
        if (onOpenSnapshot != null) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: 'Xem ảnh sự kiện này',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onOpenSnapshot,
                child: Icon(
                  Icons.image_outlined,
                  size: 13.5,
                  color: p.accent,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 6),
        Tooltip(
          message: 'Ghim sự kiện này lên đầu',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onPin,
              child: Icon(
                Icons.push_pin_outlined,
                size: 12.5,
                color: p.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeriesMeta {
  final String label;
  final Color color;
  final List<FlSpot> rawSpots;
  final String Function(double) formatter;

  const _SeriesMeta({
    required this.label,
    required this.color,
    required this.rawSpots,
    required this.formatter,
  });
}
