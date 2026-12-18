import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import '../widgets/combined_chart_and_logs_column.dart';
import '../widgets/dashboard_modals.dart';
import '../widgets/enterprise_controls.dart';
import '../widgets/status_and_metrics_column.dart';

class DashboardView extends GetView<DashboardController> {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Column(
        children: [
          _buildTopBar(context),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isDesktopViewport =
                    constraints.maxWidth >= 1024 && constraints.maxHeight >= 650;
                final double horizontalPad =
                    constraints.maxWidth >= 1600 ? 28 : 20;
                final double columnGap = constraints.maxWidth >= 1600 ? 20 : 16;

                if (isDesktopViewport) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1620),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPad,
                          vertical: 14,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildOverviewHeader(compact: true),
                            const SizedBox(height: 12),
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: 44,
                                    child: _buildLeftColumn(
                                      context,
                                      fillHeight: true,
                                    ),
                                  ),
                                  SizedBox(width: columnGap),
                                  Expanded(
                                    flex: 56,
                                    child: _buildRightColumn(
                                      context,
                                      fillHeight: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                // Responsive 1 cột khi chiều rộng < 1024px hoặc cửa sổ quá thấp
                return SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildOverviewHeader(compact: false),
                          const SizedBox(height: 12),
                          _buildLeftColumn(context, fillHeight: false),
                          const SizedBox(height: 14),
                          _buildRightColumn(context, fillHeight: false),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(
          bottom: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1620),
          child: Row(
            children: [
              // Logo + Brand title
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.textPrimary,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'PBL4 Fire Safety Monitor',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),

              const Spacer(),

              // Nút Kết nối tích hợp chỉ báo trạng thái Live / Demo / Chờ kết nối
              Obx(() {
                final connected = controller.isConnected.value;
                final demo = controller.isMockMode.value;
                final String btnLabel = connected
                    ? 'Live · ${controller.shortHostLabel}'
                    : (demo
                        ? 'Demo · Mô phỏng'
                        : 'Kết nối · ${controller.shortHostLabel}');
                final Color dotColor = connected
                    ? AppColors.onlineDot
                    : (demo ? AppColors.primaryBlue : AppColors.waitingDot);
                return EnterpriseButton(
                  label: btnLabel,
                  tooltip: connected
                      ? 'Đã kết nối SignalR (${AppConstants.signalrUrl}) — Nhấn để đổi cấu hình'
                      : (demo
                          ? 'Đang chạy dữ liệu mô phỏng (Demo) — Nhấn để tắt hoặc kết nối Backend'
                          : 'Chờ kết nối Backend (${AppConstants.signalrUrl}) — Nhấn để cấu hình'),
                  variant: EnterpriseButtonVariant.secondary,
                  compact: true,
                  leading: PulsingStatusDot(
                    color: dotColor,
                    size: 6.5,
                    pulse: connected || demo,
                  ),
                  trailing: const Icon(
                    Icons.tune_rounded,
                    size: 13,
                    color: AppColors.textMuted,
                  ),
                  onTap: () => DashboardModals.showConnectionConfigModal(
                    context,
                    controller: controller,
                  ),
                );
              }),
              const SizedBox(width: 8),

              // Nút Âm thanh: Bật/Tắt
              Obx(() {
                final enabled = controller.soundEnabled.value;
                return EnterpriseButton(
                  label: enabled ? 'Âm thanh: Bật' : 'Âm thanh: Tắt',
                  icon: enabled
                      ? Icons.volume_up_outlined
                      : Icons.volume_off_outlined,
                  variant: enabled
                      ? EnterpriseButtonVariant.secondary
                      : EnterpriseButtonVariant.ghost,
                  compact: true,
                  tooltip: enabled
                      ? 'Tắt âm thanh còi cảnh báo trên trình duyệt'
                      : 'Bật lại âm thanh còi cảnh báo',
                  onTap: controller.toggleSound,
                );
              }),
              const SizedBox(width: 12),

              // Divider mảnh & Đồng hồ cập nhật (Tabular Figures chống rung ngang)
              Container(width: 1, height: 18, color: AppColors.border),
              const SizedBox(width: 12),
              Obx(() => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13.5,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Cập nhật ${controller.lastUpdatedText}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                          fontFeatures: AppTextStyles.tabular,
                        ),
                      ),
                    ],
                  )),
            ],
          ),
        ),
      ),
    );
  }

  /// Sub-header gọn gàng — đã bỏ hoàn toàn badge "Dữ liệu minh họa" thừa thãi
  Widget _buildOverviewHeader({required bool compact}) {
    if (compact) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          const Text(
            'Tổng quan giám sát',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              letterSpacing: -0.35,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Theo dõi nhiệt độ, độ ẩm, khí và tín hiệu AI Vision trong nhà theo thời gian thực.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Obx(() => Text(
                'Thiết bị: ${controller.deviceId.value}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                  fontFeatures: AppTextStyles.tabular,
                ),
              )),
        ],
      );
    }

    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tổng quan giám sát',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'Theo dõi nhiệt độ, độ ẩm, khí và tín hiệu AI Vision trong nhà.',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildLeftColumn(BuildContext context, {required bool fillHeight}) {
    return StatusAndMetricsColumn(
      controller: controller,
      fillHeight: fillHeight,
      onOpenTempModal: () {
        DashboardModals.showMetricModal(
          context,
          controller: controller,
          icon: Icons.thermostat_outlined,
          title: 'Nhiệt độ',
          subtitle: 'Cảm biến nhiệt trong nhà (DHT20)',
          valueGetter: () => controller.temperature.value,
          valueFormatter: (v) => DashboardController.formatDecimalVi(v),
          unitText: '°C',
          statusPillTextBuilder: (v) {
            final t = controller.tempThresholdC.value;
            return v >= t ? 'Vượt mốc ${t.toInt()} °C' : 'Trong dải ổn định';
          },
          statusPillColorBuilder: (v) => v >= controller.tempThresholdC.value
              ? AppColors.tempColor
              : AppColors.onlineText,
          lineColor: AppColors.tempColor,
          thresholdColor: const Color(0xFFD97706),
          thresholdValue: AppConstants.tempWarningThreshold,
          thresholdLegend: 'Mốc ${AppConstants.tempWarningThreshold.toInt()} °C',
          thresholdValueGetter: () => controller.tempThresholdC.value,
          thresholdLegendBuilder: (t) => 'Mốc ${t.toInt()} °C',
          minY: 20,
          maxY: 60,
          yInterval: 10,
          spotsGetter: () => controller.tempChartData.toList(),
        );
      },
      onOpenHumidityModal: () {
        DashboardModals.showMetricModal(
          context,
          controller: controller,
          icon: Icons.water_drop_outlined,
          title: 'Độ ẩm',
          subtitle: 'Cảm biến độ ẩm tương đối (DHT20)',
          valueGetter: () => controller.humidity.value,
          valueFormatter: (v) => v.toStringAsFixed(0),
          unitText: '%',
          statusPillTextBuilder: (v) =>
              v >= 70.0 ? 'Vượt mốc 70%' : 'Trong dải theo dõi',
          statusPillColorBuilder: (v) =>
              v >= 70.0 ? AppColors.tempColor : AppColors.humidityColor,
          lineColor: AppColors.humidityColor,
          thresholdColor: const Color(0xFF64748B),
          thresholdValue: 70.0,
          thresholdLegend: 'Mốc 70%',
          minY: 0,
          maxY: 100,
          yInterval: 25,
          spotsGetter: () => controller.humidityChartData.toList(),
        );
      },
      onOpenGasModal: () {
        DashboardModals.showMetricModal(
          context,
          controller: controller,
          icon: Icons.air_outlined,
          title: 'Khí Gas/Khói',
          subtitle: 'Cảm biến Gas/Khói trong nhà (MQ-2 / MQ-135)',
          valueGetter: () => controller.gasLevel.value,
          valueFormatter: (v) => v.toStringAsFixed(0),
          unitText: 'ppm',
          statusPillTextBuilder: (v) {
            final t = controller.gasThresholdPpm.value;
            return v >= t
                ? 'Vượt mốc ${t.toInt()} ppm'
                : 'Dưới mốc ${t.toInt()} ppm';
          },
          statusPillColorBuilder: (v) => v >= controller.gasThresholdPpm.value
              ? const Color(0xFFDC2626)
              : AppColors.gasColor,
          lineColor: AppColors.gasColor,
          thresholdColor: const Color(0xFFD97706),
          thresholdValue: AppConstants.gasDisplayThreshold,
          thresholdLegend: 'Mốc ${AppConstants.gasDisplayThreshold.toInt()} ppm',
          thresholdValueGetter: () => controller.gasThresholdPpm.value,
          thresholdLegendBuilder: (t) => 'Mốc ${t.toInt()} ppm',
          minY: 0,
          maxY: 2000,
          yInterval: 500,
          spotsGetter: () => controller.gasChartData.toList(),
        );
      },
      onOpenVisionModal: () => DashboardModals.showSnapshotHistoryModal(
        context,
        controller: controller,
      ),
    );
  }

  Widget _buildRightColumn(BuildContext context, {required bool fillHeight}) {
    return CombinedChartAndLogsColumn(
      controller: controller,
      fillHeight: fillHeight,
      onOpenSnapshotHistory: () => DashboardModals.showSnapshotHistoryModal(
        context,
        controller: controller,
      ),
      onOpenEventSnapshot: (event) => DashboardModals.showSnapshotHistoryModal(
        context,
        controller: controller,
        initialSnapshotId: event.snapshotId,
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1620),
          child: Row(
            children: [
              const Icon(Icons.sensors, size: 13, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Obx(() => Text(
                      'Nguồn dữ liệu: cảm biến trong nhà + AI Vision · ${controller.hostDisplayLabel}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontFeatures: AppTextStyles.tabular,
                      ),
                    )),
              ),
              const Icon(Icons.schedule, size: 12.5, color: AppColors.textMuted),
              const SizedBox(width: 4),
              const Text(
                'Múi giờ UTC+7',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
