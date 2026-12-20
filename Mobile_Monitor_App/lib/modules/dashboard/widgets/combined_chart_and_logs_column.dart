import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

/// Biểu đồ tổng hợp (3 đường cảm biến thật: Nhiệt độ, Độ ẩm, Khí Gas/Khói + Trạng thái 0–4)
/// với bộ lọc dạng Segmented Control / Flat Tab có vạch chỉ báo 2px trượt mượt.
class CombinedChartCard extends StatelessWidget {
  final DashboardController controller;
  final bool fillHeight;

  const CombinedChartCard({
    super.key,
    required this.controller,
    required this.fillHeight,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final p = context.palette;
      final reduced = controller.reducedMotion.value;
      final showTemp = controller.showTempSeries.value;
      final showHum = controller.showHumiditySeries.value;
      final showGas = controller.showGasSeries.value;
      final showStatus = controller.showStatusSeries.value;

      final rawTemps = controller.tempChartData.toList();
      final rawHums = controller.humidityChartData.toList();
      final rawGas = controller.gasChartData.toList();
      final rawStatus = controller.statusChartData.toList();
      final timestamps = controller.sampleTimestamps.toList();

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

      final Widget normalizedChart = RepaintBoundary(
        child: LineChart(
          LineChartData(
            minX: minX,
            maxX: maxX,
            minY: 0,
            maxY: 100,
            clipData: const FlClipData.all(),
            lineTouchData: LineTouchData(
              enabled: true,
              handleBuiltInTouches: true,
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
                          text: '● ',
                          style: TextStyle(
                            color: meta.color,
                            fontSize: 9.5,
                            height: 1.25,
                          ),
                        ),
                        TextSpan(
                          text: '${meta.label}: ',
                          style: AppTextStyles.sans(
                            color: const Color(0xFFD1D5DB),
                            fontSize: 10.5,
                            height: 1.25,
                          ),
                        ),
                        TextSpan(
                          text: meta.formatter(rawVal),
                          style: AppTextStyles.mono(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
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
                    style: AppTextStyles.mono(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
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
            lineBarsData: normalizedLines,
          ),
          duration: Duration.zero,
        ),
      );

      final Widget statusChart = RepaintBoundary(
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
                    '$timeStr · ${tier.code} ${tier.shortName}',
                    AppTextStyles.mono(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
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
                        controller.formatAxisTime(timestamps[idx]),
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
                        style: AppTextStyles.sans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                          letterSpacing: -0.1,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Chuẩn hóa % dải đo · 0–60 °C · 0–100% RH · 0–${gasScaleMax.toInt()} ppm',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 11,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  controller.chartWindowBadgeText,
                  style: AppTextStyles.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: p.textMuted,
                  ),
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
                Expanded(child: _buildShimmerChart(context, reduced))
              else
                SizedBox(
                  height: 200,
                  child: _buildShimmerChart(context, reduced),
                ),
            ] else ...[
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

  Widget _buildShimmerChart(BuildContext context, bool reduced) {
    final p = context.palette;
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
          ShimmerBox(height: 14, radius: 5, reducedMotion: reduced),
          const SizedBox(height: 12),
          ShimmerBox(height: 14, radius: 5, reducedMotion: reduced),
          const SizedBox(height: 12),
          ShimmerBox(height: 14, radius: 5, reducedMotion: reduced),
          const SizedBox(height: 14),
          Text(
            'Đang chờ luồng dữ liệu thời gian thực (UTC+7)',
            style: AppTextStyles.sans(fontSize: 11.5, color: p.textSecondary),
          ),
        ],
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

/// Panel phải: Nhật ký cảnh báo thời gian thực (tối đa 50 mục)
/// - Dòng mới trượt nhẹ và lóe nền ngữ nghĩa 1.2s rồi tắt dần
/// - Nút `Xem ảnh` CHỈ hiển thị khi `level > 0` và có snapshot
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
  int _hoveredIndex = -1;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _setHover(int index) {
    if (_hoveredIndex == index) return;
    setState(() => _hoveredIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Obx(() {
      final p = context.palette;
      final logs = controller.eventLogs;
      final highlightId = controller.latestAlertHighlightId.value;
      final reduced = controller.reducedMotion.value;
      final hasData = controller.hasData;

      Widget listContent;
      if (!hasData && logs.isEmpty) {
        listContent = Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: List.generate(
              4,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ShimmerBox(
                  height: 54,
                  radius: 10,
                  reducedMotion: reduced,
                ),
              ),
            ),
          ),
        );
      } else if (logs.isEmpty) {
        listContent = Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.history_rounded, size: 28, color: p.textMuted),
                const SizedBox(height: 8),
                Text(
                  'Chưa có sự kiện cảnh báo nào.',
                  style: AppTextStyles.sans(
                    fontSize: 12,
                    color: p.textSecondary,
                  ),
                ),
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
                  : const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.only(right: 6),
              itemCount: logs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final ev = logs[idx];
                return _AlertLogTile(
                  key: ValueKey(ev.id),
                  event: ev,
                  isHovered: _hoveredIndex == idx,
                  isNewlyAdded: ev.id == highlightId && idx == 0,
                  reducedMotion: reduced,
                  onHoverEnter: () => _setHover(idx),
                  onOpenSnapshot: () => widget.onOpenEventSnapshot(ev),
                );
              },
            ),
          ),
        );
      }

      return ExecutiveCard(
        padding: const EdgeInsets.all(16),
        reducedMotion: reduced,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nhật ký cảnh báo',
                        style: AppTextStyles.sans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                          letterSpacing: -0.1,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Đồng bộ thời gian thực · tối đa ${DashboardController.maxEventHistory} sự kiện',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 11,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    '${logs.length}',
                    style: AppTextStyles.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Mới nhất ở trên · UTC+7',
                    style: AppTextStyles.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  ),
                ),
                EnterpriseButton(
                  label: 'Lịch sử Snapshot',
                  icon: Icons.photo_library_outlined,
                  variant: EnterpriseButtonVariant.ghost,
                  compact: true,
                  reducedMotion: reduced,
                  onTap: widget.onOpenSnapshotTab,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Divider(height: 1, color: p.divider),
            const SizedBox(height: 10),
            if (widget.fillHeight)
              Expanded(child: listContent)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: listContent,
              ),
          ],
        ),
      );
    });
  }
}

class _AlertLogTile extends StatefulWidget {
  final DashboardEventItem event;
  final bool isHovered;
  final bool isNewlyAdded;
  final bool reducedMotion;
  final VoidCallback onHoverEnter;
  final VoidCallback onOpenSnapshot;

  const _AlertLogTile({
    super.key,
    required this.event,
    required this.isHovered,
    required this.isNewlyAdded,
    required this.reducedMotion,
    required this.onHoverEnter,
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
    final ev = widget.event;
    final tier = RiskTierInfo.fromLevel(ev.level);
    final bool canView = ev.level > 0 && ev.canViewSnapshot;

    Widget buildRow(double flashProgress) {
      // Flash từ 1 -> 0 trong 1.2s rồi tắt hẳn
      final double flashAlpha = _flashCtrl == null
          ? 0.0
          : (1.0 - Curves.easeOut.transform(flashProgress)) *
              (p.isDark ? 0.20 : 0.16);

      final Color baseBg = widget.isHovered
          ? p.hoverSurface
          : p.subtleSurface.withValues(alpha: p.isDark ? 0.55 : 0.65);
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
                : (widget.isHovered ? p.borderHover : p.border),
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
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: tier.bgFor(p),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: tier.borderFor(p)),
                  ),
                  child: Text(
                    tier.badgeLabel,
                    style: AppTextStyles.mono(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: tier.textFor(p),
                    ),
                  ),
                ),
                const Spacer(),
                if (canView)
                  EnterpriseButton(
                    label: 'Xem ảnh',
                    icon: Icons.image_outlined,
                    variant: EnterpriseButtonVariant.accentTint,
                    accentColor: tier.accentColor,
                    compact: true,
                    reducedMotion: widget.reducedMotion,
                    onTap: widget.onOpenSnapshot,
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              ev.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.sans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              ev.source,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.sans(
                fontSize: 10.5,
                color: p.textMuted,
              ),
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
                final slide = (1.0 - Curves.easeOutCubic.transform(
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

    return MouseRegion(
      cursor: canView ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => widget.onHoverEnter(),
      child: GestureDetector(
        onTap: canView ? widget.onOpenSnapshot : null,
        behavior: HitTestBehavior.opaque,
        child: tile,
      ),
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
