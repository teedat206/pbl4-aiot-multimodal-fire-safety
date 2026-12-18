import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

class CombinedChartAndLogsColumn extends StatefulWidget {
  final DashboardController controller;
  final bool fillHeight;
  final VoidCallback onOpenSnapshotHistory;
  final void Function(DashboardEventItem event) onOpenEventSnapshot;

  const CombinedChartAndLogsColumn({
    super.key,
    required this.controller,
    required this.fillHeight,
    required this.onOpenSnapshotHistory,
    required this.onOpenEventSnapshot,
  });

  @override
  State<CombinedChartAndLogsColumn> createState() =>
      _CombinedChartAndLogsColumnState();
}

class _CombinedChartAndLogsColumnState
    extends State<CombinedChartAndLogsColumn> {
  final ScrollController _logsScrollController = ScrollController();
  int _hoveredLogIndex = -1;

  void _setHoveredLog(int index) {
    if (_hoveredLogIndex != index) {
      setState(() => _hoveredLogIndex = index);
    }
  }

  @override
  void dispose() {
    _logsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chartCard = _buildCombinedChartCard();
    final logsCard = _buildAlertLogsCard();

    if (widget.fillHeight) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 56, child: chartCard),
          const SizedBox(height: 14),
          Expanded(flex: 44, child: logsCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        chartCard,
        const SizedBox(height: 14),
        logsCard,
      ],
    );
  }

  Widget _buildCombinedChartCard() {
    final controller = widget.controller;

    return Obx(() {
      final showTemp = controller.showTempSeries.value;
      final showHum = controller.showHumiditySeries.value;
      final showGas = controller.showGasSeries.value;
      final showStatus = controller.showStatusSeries.value;

      final rawTemps = controller.tempChartData.toList();
      final rawHums = controller.humidityChartData.toList();
      final rawGas = controller.gasChartData.toList();
      final rawStatus = controller.statusChartData.toList();
      final timestamps = controller.sampleTimestamps.toList();

      // Chuẩn hóa trục X về cửa sổ chỉ số cố định 0..length-1 để tránh lệch nhịp minX/maxX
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
      final gasScaleMax = controller.gasThresholdPpm.value >= 1500.0
          ? 2000.0
          : (controller.gasThresholdPpm.value * 1.25).clamp(500.0, 5000.0);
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

      // Lưu metadata song song với danh sách đường đang bật để tooltip hiển thị đúng giá trị thật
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

      final Widget normalizedChart = LineChart(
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
                    const FlLine(
                      color: Color(0xFF94A3B8),
                      strokeWidth: 1,
                      dashArray: [3, 3],
                    ),
                    FlDotData(
                      show: true,
                      getDotPainter: (spot, _, bar, __) => FlDotCirclePainter(
                        radius: 3.5,
                        color: bar.color ?? AppColors.primaryBlue,
                        strokeWidth: 2,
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
              tooltipPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tooltipBorder: const BorderSide(
                color: Color(0xFF334155),
                width: 0.8,
              ),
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
                    const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 9.5,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTextStyles.tabular,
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
                        style: const TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 10.5,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      TextSpan(
                        text: meta.formatter(rawVal),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTextStyles.tabular,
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
            getDrawingHorizontalLine: (_) => const FlLine(
              color: Color(0xFFE2E8F0),
              strokeWidth: 0.7,
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 25,
                reservedSize: 28,
                getTitlesWidget: (v, _) => Text(
                  '${v.toInt()}',
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                    fontFeatures: AppTextStyles.tabular,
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
      );

      final Widget statusChart = LineChart(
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
              getTooltipColor: (_) => AppColors.tooltipBg,
              tooltipRoundedRadius: 8,
              tooltipMargin: 10,
              tooltipPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              tooltipBorder: const BorderSide(
                color: Color(0xFF334155),
                width: 0.8,
              ),
              maxContentWidth: 190,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (touchedSpots) => touchedSpots.map((ts) {
                final idx = ts.spotIndex;
                final tier = RiskTierInfo.fromLevel(ts.y.round());
                final timeStr = (idx >= 0 && idx < timestamps.length)
                    ? DashboardController.formatHms(timestamps[idx])
                    : '--:--';
                return LineTooltipItem(
                  '$timeStr · ${tier.code} ${tier.shortName}',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTextStyles.tabular,
                  ),
                );
              }).toList(),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 1,
            getDrawingHorizontalLine: (_) => const FlLine(
              color: Color(0xFFE2E8F0),
              strokeWidth: 0.6,
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 28,
                getTitlesWidget: (v, _) => Text(
                  'T${v.toInt()}',
                  style: const TextStyle(
                    fontSize: 9,
                    color: AppColors.textMuted,
                    fontFeatures: AppTextStyles.tabular,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 18,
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
                      style: const TextStyle(
                        fontSize: 9.5,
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
                      AppColors.statusSeriesColor.withValues(alpha: 0.14),
                      AppColors.statusSeriesColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
          ],
        ),
        duration: Duration.zero,
      );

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
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Biểu đồ tổng hợp',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.1,
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Tín hiệu chuẩn hóa theo % dải đo; trạng thái có trục riêng (rê chuột để xem chi tiết).',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.pageBackground,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    controller.chartWindowBadgeText,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                      fontFeatures: AppTextStyles.tabular,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),

            // 4 Interactive Toggle Chips (3 đường cảm biến thật + Trạng thái)
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                _FilterChipToggle(
                  label: 'Nhiệt độ',
                  color: AppColors.tempColor,
                  selected: showTemp,
                  onTap: () => controller.showTempSeries.toggle(),
                ),
                _FilterChipToggle(
                  label: 'Độ ẩm',
                  color: AppColors.humidityColor,
                  selected: showHum,
                  onTap: () => controller.showHumiditySeries.toggle(),
                ),
                _FilterChipToggle(
                  label: 'Gas/Khói',
                  color: AppColors.gasColor,
                  selected: showGas,
                  onTap: () => controller.showGasSeries.toggle(),
                ),
                _FilterChipToggle(
                  label: 'Trạng thái',
                  color: AppColors.statusSeriesColor,
                  selected: showStatus,
                  onTap: () => controller.showStatusSeries.toggle(),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (timestamps.isEmpty) ...[
              if (widget.fillHeight)
                Expanded(child: _buildEmptyChartPlaceholder())
              else
                SizedBox(height: 210, child: _buildEmptyChartPlaceholder()),
            ] else ...[
              // Chart 1: % dải đo (3 đường thật: Nhiệt độ, Độ ẩm, Khí Gas/Khói)
              const Text(
                '% dải đo',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              if (widget.fillHeight)
                Expanded(flex: 62, child: normalizedChart)
              else
                SizedBox(height: 140, child: normalizedChart),
              const SizedBox(height: 6),

              // Chart 2: Trạng thái (0–4)
              const Text(
                'Trạng thái (0–4)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              if (widget.fillHeight)
                Expanded(flex: 38, child: statusChart)
              else
                SizedBox(height: 82, child: statusChart),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Dải chuẩn hóa: 0–60 °C · 0–100% RH · 0–${gasScaleMax.toInt()} ppm',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const Text(
                  'UTC+7',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildEmptyChartPlaceholder() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.pageBackground,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.show_chart_rounded, size: 28, color: AppColors.textMuted),
            SizedBox(height: 6),
            Text(
              'Đang chờ dữ liệu thời gian thực từ Backend...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Mở nút Kết nối trên thanh trên cùng để cấu hình URL hoặc bật chế độ Demo.',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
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
      barWidth: 1.9,
      dotData: const FlDotData(show: false),
    );
  }

  Widget _buildAlertLogsCard() {
    final controller = widget.controller;

    return Obx(() {
      final logs = controller.eventLogs;

      final Widget listSection = logs.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Chưa có sự kiện cảnh báo nào được ghi nhận.',
                  style:
                      TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
            )
          : MouseRegion(
              onExit: (_) => _setHoveredLog(-1),
              child: Scrollbar(
                controller: _logsScrollController,
                thumbVisibility: true,
                thickness: 4,
                radius: const Radius.circular(6),
                child: ListView.separated(
                  controller: _logsScrollController,
                  itemCount: logs.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: AppColors.divider),
                  itemBuilder: (_, index) {
                    final ev = logs[index];
                    return _AlertLogRow(
                      event: ev,
                      isHovered: _hoveredLogIndex == index,
                      onHoverEnter: () => _setHoveredLog(index),
                      onHoverExit: () {
                        if (_hoveredLogIndex == index) {
                          _setHoveredLog(-1);
                        }
                      },
                      onOpenSnapshot: ev.canViewSnapshot
                          ? () => widget.onOpenEventSnapshot(ev)
                          : null,
                    );
                  },
                ),
              ),
            );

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
            // Header
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nhật ký cảnh báo',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.1,
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Chọn dòng có nhãn Xem ảnh để mở ảnh snapshot tương ứng.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${logs.length} sự kiện',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                      fontFeatures: AppTextStyles.tabular,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                EnterpriseButton(
                  label: 'Lịch sử snapshot',
                  icon: Icons.photo_library_outlined,
                  variant: EnterpriseButtonVariant.secondary,
                  compact: true,
                  onTap: widget.onOpenSnapshotHistory,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Fixed Table Header
            Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
              decoration: const BoxDecoration(
                color: AppColors.pageBackground,
                borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
                border: Border(
                  top: BorderSide(color: AppColors.border),
                  bottom: BorderSide(color: AppColors.border),
                ),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: Text('Thời gian',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary)),
                  ),
                  Expanded(
                    flex: 5,
                    child: Text('Sự kiện',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text('Nguồn',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text('Trạng thái',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary)),
                  ),
                  SizedBox(width: 102),
                ],
              ),
            ),

            // Internal Scrollable Body
            if (widget.fillHeight)
              Expanded(child: listSection)
            else
              SizedBox(height: 220, child: listSection),
          ],
        ),
      );
    });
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

class _AlertLogRow extends StatelessWidget {
  final DashboardEventItem event;
  final bool isHovered;
  final VoidCallback onHoverEnter;
  final VoidCallback onHoverExit;
  final VoidCallback? onOpenSnapshot;

  const _AlertLogRow({
    required this.event,
    required this.isHovered,
    required this.onHoverEnter,
    required this.onHoverExit,
    required this.onOpenSnapshot,
  });

  @override
  Widget build(BuildContext context) {
    final ev = event;
    final tier = RiskTierInfo.fromLevel(ev.level);
    final bool clickable = onOpenSnapshot != null;

    return MouseRegion(
      cursor: clickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => onHoverEnter(),
      onExit: (_) => onHoverExit(),
      child: GestureDetector(
        onTap: onOpenSnapshot,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          color: isHovered ? const Color(0x80F1F5F9) : Colors.transparent,
          child: Row(
            children: [
              SizedBox(
                width: 70,
                child: Text(
                  DashboardController.formatHms(ev.timestamp),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    fontFeatures: AppTextStyles.tabular,
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    ev.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: clickable ? FontWeight.w600 : FontWeight.w500,
                      color: clickable && isHovered
                          ? AppColors.primaryBlue
                          : clickable
                              ? const Color(0xFF1E40AF)
                              : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    ev.source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: tier.bgColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: tier.borderColor.withValues(alpha: 0.75)),
                    ),
                    child: Text(
                      tier.badgeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: tier.textColor,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 102,
                child: clickable
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: EnterpriseButton(
                            label: 'Xem ảnh',
                            icon: Icons.image_outlined,
                            variant: EnterpriseButtonVariant.accentTint,
                            accentColor: AppColors.primaryBlue,
                            compact: true,
                            isActive: isHovered,
                            onTap: onOpenSnapshot,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChipToggle extends StatefulWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipToggle({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_FilterChipToggle> createState() => _FilterChipToggleState();
}

class _FilterChipToggleState extends State<_FilterChipToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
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
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? widget.color.withValues(alpha: _hovered ? 0.14 : 0.08)
                : _hovered
                    ? AppColors.subtleSurface
                    : AppColors.pageBackground,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected
                  ? widget.color.withValues(alpha: _hovered ? 0.55 : 0.35)
                  : _hovered
                      ? AppColors.borderStrong
                      : AppColors.border,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? widget.color : AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
