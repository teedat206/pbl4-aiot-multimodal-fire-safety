import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'dashboard_modals.dart';
import 'enterprise_controls.dart';

/// Cụm Trạng thái tổng (T0–T4) + Lưới 2×2 thẻ cảm biến Arc Gauge & AI Vision (C1 + C4)
class StatusAndMetricsSection extends StatelessWidget {
  final DashboardController controller;
  final VoidCallback onOpenTempModal;
  final VoidCallback onOpenHumidityModal;
  final VoidCallback onOpenGasModal;
  final VoidCallback onOpenVisionSnapshot;
  final VoidCallback? onOpenQuickUrlModal;

  const StatusAndMetricsSection({
    super.key,
    required this.controller,
    required this.onOpenTempModal,
    required this.onOpenHumidityModal,
    required this.onOpenGasModal,
    required this.onOpenVisionSnapshot,
    this.onOpenQuickUrlModal,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStatusOverviewCard(context),
        const SizedBox(height: 14),
        _buildMetricsGrid(context),
      ],
    );
  }

  Widget _buildStatusOverviewCard(BuildContext context) {
    return Obx(() {
      final p = context.palette;
      final hasData = controller.hasData;
      final connected = controller.isConnected.value;
      final reconnecting = controller.isReconnecting.value;
      final countdown = controller.reconnectCountdownSec.value;
      final level = controller.currentAiClass.value;
      final tier = RiskTierInfo.fromLevel(level);
      final reduced = controller.reducedMotion.value ||
          MediaQuery.disableAnimationsOf(context);
      final bool isAlertLevel = hasData && level >= 1;
      final bool isFireEmergency = hasData && level == 4;

      final Color? cardGlow = isAlertLevel ? tier.accentColor : null;
      final Color visionColor = !hasData
          ? p.textMuted
          : (controller.yoloClass.value > 0
              ? AppColors.tier3Danger
              : AppColors.tier0Safe);

      return ExecutiveCard(
        padding: const EdgeInsets.all(16),
        glowColor: cardGlow,
        pulseAlertBorder: isFireEmergency,
        reducedMotion: reduced,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top bar of Status card
            Row(
              children: [
                Text(
                  'Trạng thái hệ thống',
                  style: AppTextStyles.cardTitle(color: p.textPrimary),
                ),
                const SizedBox(width: 10),
                if (hasData)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: tier.bgFor(p),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: tier.borderFor(p)),
                    ),
                    child: Text(
                      tier.badgeLabel,
                      style: AppTextStyles.sans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: tier.textFor(p),
                        tabularFigures: true,
                      ),
                    ),
                  ),
                const Spacer(),
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        controller.yoloClass.value > 0 && hasData
                            ? Icons.local_fire_department_rounded
                            : Icons.visibility_outlined,
                        size: 13,
                        color: visionColor,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          controller.aiVisionSummaryText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.sans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: visionColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Status Banner: Empty State tối giản khi mất kết nối (C4) / Chờ gói đầu khi đã nối
            if (!hasData)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: p.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: p.border),
                ),
                child: connected
                    ? Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.hoverSurface,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: p.border),
                            ),
                            child: Icon(
                              Icons.sensors_outlined,
                              size: 18,
                              color: AppColors.tier0Safe,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Đã kết nối Backend — chờ gói telemetry đầu tiên',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.cardTitle(
                                      color: p.textPrimary),
                                ),
                                const SizedBox(height: 5),
                                ShimmerBox(
                                  width: 210,
                                  height: 9,
                                  radius: 4,
                                  reducedMotion: reduced,
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: p.hoverSurface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: p.border),
                                ),
                                child: Icon(
                                  Icons.cloud_off_outlined,
                                  size: 17,
                                  color: p.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      reconnecting
                                          ? 'Đang kết nối lại tới ${controller.hostDisplayLabel}…'
                                          : (countdown > 0
                                              ? 'Chưa kết nối Backend · Thử lại sau ${countdown}s…'
                                              : 'Chưa kết nối tới Backend (${controller.hostDisplayLabel})'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.cardTitle(
                                        color: p.textPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      'Kiểm tra đường truyền Tunnel hoặc bật chế độ Demo để xem trước giao diện.',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 7,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              EnterpriseButton(
                                label: 'Thử kết nối lại',
                                icon: Icons.refresh_rounded,
                                variant: EnterpriseButtonVariant.primary,
                                compact: true,
                                reducedMotion: reduced,
                                onTap: () => controller.retryConnectionNow(),
                              ),
                              EnterpriseButton(
                                label: 'Chạy chế độ Demo',
                                icon: Icons.play_arrow_rounded,
                                variant: EnterpriseButtonVariant.secondary,
                                compact: true,
                                reducedMotion: reduced,
                                onTap: () => controller.setDemoMode(true),
                              ),
                              EnterpriseButton(
                                label: 'Đổi URL Server',
                                variant: EnterpriseButtonVariant.ghost,
                                compact: true,
                                reducedMotion: reduced,
                                onTap: onOpenQuickUrlModal ??
                                    () => DashboardModals.showQuickServerUrlModal(
                                          context,
                                          controller: controller,
                                        ),
                              ),
                            ],
                          ),
                        ],
                      ),
              )
            else
              AnimatedContainer(
                duration: controller
                    .motionDuration(const Duration(milliseconds: 260)),
                curve: Curves.easeOutCubic,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: tier.subtleTintFor(p),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: tier.borderFor(p), width: 1),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: tier.accentColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: tier.accentColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(tier.icon, color: tier.accentColor, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tier.bannerTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.cardTitle(
                              color: p.textPrimary,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            controller.statusDetailDescription,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.subtitle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 12),

            // 5-tier scale T0–T4 with glowing edge on active tier
            Row(
              children: RiskTierInfo.allTiers.map((t) {
                final bool isActive = hasData && t.level == level;
                return Expanded(
                  child: AnimatedContainer(
                    duration: controller
                        .motionDuration(const Duration(milliseconds: 240)),
                    curve: Curves.easeOutCubic,
                    margin: EdgeInsets.only(right: t.level < 4 ? 8 : 0),
                    padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                    decoration: BoxDecoration(
                      color: isActive ? t.bgFor(p) : p.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: isActive ? t.accentColor : p.border,
                        width: isActive ? 1.3 : 1,
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: t.accentColor.withValues(
                                  alpha: p.isDark ? 0.25 : 0.14,
                                ),
                                blurRadius: 12,
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.code,
                          style: AppTextStyles.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isActive ? t.textFor(p) : p.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          t.shortName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.sans(
                            fontSize: 11,
                            fontWeight:
                                isActive ? FontWeight.w600 : FontWeight.w500,
                            color: isActive ? p.textPrimary : p.textSecondary,
                            height: 1.3,
                          ),
                        ),
                        Text(
                          t.shortDesc,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.sans(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w400,
                            color: isActive ? t.textFor(p) : p.textMuted,
                            height: 1.35,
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

  Widget _buildMetricsGrid(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool twoCols = constraints.maxWidth >= 520;
        final cards = [
          _buildTempCard(),
          _buildHumidityCard(),
          _buildGasCard(),
          _buildAiVisionCard(),
        ];

        if (!twoCols) {
          return Column(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i < cards.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }

        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[3]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTempCard() {
    return Builder(
      builder: (context) => Obx(() {
        final hasData = controller.hasData;
        final connected = controller.isConnected.value;
        final v = controller.temperature.value;
        final threshold = controller.tempThresholdC.value;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);
        final over = hasData && v >= threshold;
        final rapid = hasData && controller.isTempRapidRise.value;
        final pct = hasData ? (v / threshold).clamp(0.0, 1.0) : 0.0;
        final Color gaugeColor = over
            ? (v >= 55.0 ? AppColors.tier3Danger : AppColors.tier1Heat)
            : (rapid ? AppColors.tier1Heat : AppColors.tempColor);

        return _ExecutiveMetricGaugeCard(
          title: 'Nhiệt độ',
          icon: Icons.thermostat_outlined,
          accentColor: gaugeColor,
          glowColor: over ? gaugeColor : (rapid ? AppColors.tier1Heat : null),
          hasData: hasData,
          isConnected: connected,
          numericValue: v,
          formatValue: (val) => DashboardController.formatDecimalVi(val),
          unitText: '°C',
          velocityText: controller.tempVelocityText,
          velocityDirection: controller.tempVelocityDirection,
          isRapidRise: rapid,
          rapidColor: AppColors.tier1Heat,
          statusText: over
              ? 'Vượt mốc ${threshold.toInt()} °C'
              : 'Mốc ${threshold.toInt()} °C · Ổn định',
          statusHighlight: over,
          minMaxText: controller.tempMinMaxText,
          gaugeProgress: pct,
          gaugeCenterText: hasData ? '${(pct * 100).round()}%' : '--',
          gaugeSubText: 'ngưỡng',
          reducedMotion: reduced,
          onTap: onOpenTempModal,
        );
      }),
    );
  }

  Widget _buildHumidityCard() {
    return Builder(
      builder: (context) => Obx(() {
        final hasData = controller.hasData;
        final connected = controller.isConnected.value;
        final v = controller.humidity.value;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);
        final pct = hasData ? (v / 100.0).clamp(0.0, 1.0) : 0.0;

        return _ExecutiveMetricGaugeCard(
          title: 'Độ ẩm',
          icon: Icons.water_drop_outlined,
          accentColor: AppColors.humidityColor,
          glowColor: null,
          hasData: hasData,
          isConnected: connected,
          numericValue: v,
          formatValue: (val) => val.toStringAsFixed(0),
          unitText: '%',
          statusText:
              v >= 70.0 && hasData ? 'Độ ẩm cao (≥70%)' : 'Trong dải ổn định',
          statusHighlight: false,
          minMaxText: controller.humidityMinMaxText,
          gaugeProgress: pct,
          gaugeCenterText: hasData ? '${v.toStringAsFixed(0)}%' : '--',
          gaugeSubText: 'RH',
          reducedMotion: reduced,
          onTap: onOpenHumidityModal,
        );
      }),
    );
  }

  Widget _buildGasCard() {
    return Builder(
      builder: (context) => Obx(() {
        final hasData = controller.hasData;
        final connected = controller.isConnected.value;
        final v = controller.gasLevel.value;
        final threshold = controller.gasThresholdPpm.value;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);
        final over = hasData && v >= threshold;
        final rapid = hasData && controller.isGasRapidRise.value;
        final pct =
            hasData && threshold > 0 ? (v / threshold).clamp(0.0, 1.0) : 0.0;
        final Color gaugeColor = over
            ? AppColors.tier3Danger
            : (rapid || pct >= 0.75
                ? AppColors.tier2Early
                : AppColors.gasColor);

        return _ExecutiveMetricGaugeCard(
          title: 'Khí Gas / Khói',
          icon: Icons.air_outlined,
          accentColor: gaugeColor,
          glowColor: over
              ? AppColors.tier3Danger
              : (rapid ? AppColors.tier2Early : null),
          hasData: hasData,
          isConnected: connected,
          numericValue: v,
          formatValue: (val) => val.toStringAsFixed(0),
          unitText: 'ppm',
          velocityText: controller.gasVelocityText,
          velocityDirection: controller.gasVelocityDirection,
          isRapidRise: rapid,
          rapidColor: AppColors.tier2Early,
          statusText: over
              ? 'Vượt mốc ${threshold.toInt()} ppm'
              : 'Mốc ${threshold.toInt()} ppm · An toàn',
          statusHighlight: over,
          minMaxText: controller.gasMinMaxText,
          gaugeProgress: pct,
          gaugeCenterText: hasData ? '${(pct * 100).round()}%' : '--',
          gaugeSubText: 'ngưỡng',
          reducedMotion: reduced,
          onTap: onOpenGasModal,
        );
      }),
    );
  }

  Widget _buildAiVisionCard() {
    return Builder(
      builder: (context) => Obx(() {
        final hasData = controller.hasData;
        final connected = controller.isConnected.value;
        final yoloCls = controller.yoloClass.value;
        final conf = controller.yoloConf.value;
        final statusLabel = controller.yoloClassLabel.value;
        final snapCount = controller.snapshotHistory.length;
        final latestSnap = controller.latestVisionSnapshot;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);
        final isAlert = hasData && yoloCls > 0;

        return _ExecutiveAiVisionCard(
          hasData: hasData,
          isConnected: connected,
          isAlert: isAlert,
          yoloClass: yoloCls,
          statusText: hasData ? statusLabel : '--',
          confidence: conf,
          snapshotCount: snapCount,
          snapshotUrl: latestSnap.url,
          snapshotBytes: latestSnap.bytes,
          reducedMotion: reduced,
          onOpenSnapshot: onOpenVisionSnapshot,
          onZoomThumbnail: () {
            final hasImg = (latestSnap.bytes != null &&
                    latestSnap.bytes!.isNotEmpty) ||
                (latestSnap.url != null && latestSnap.url!.isNotEmpty);
            if (hasImg) {
              DashboardModals.showZoomedImageModal(
                context,
                controller: controller,
                imageUrl: latestSnap.url,
                imageBytes: latestSnap.bytes,
                title: latestSnap.title,
              );
            } else {
              onOpenVisionSnapshot();
            }
          },
        );
      }),
    );
  }
}

class _ExecutiveMetricGaugeCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final Color? glowColor;
  final bool hasData;
  final bool isConnected;
  final double numericValue;
  final String Function(double) formatValue;
  final String unitText;
  final String? velocityText;
  final int velocityDirection;
  final bool isRapidRise;
  final Color rapidColor;
  final String statusText;
  final bool statusHighlight;
  final String minMaxText;
  final double gaugeProgress;
  final String gaugeCenterText;
  final String gaugeSubText;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _ExecutiveMetricGaugeCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.glowColor,
    required this.hasData,
    required this.isConnected,
    required this.numericValue,
    required this.formatValue,
    required this.unitText,
    this.velocityText,
    this.velocityDirection = 0,
    this.isRapidRise = false,
    this.rapidColor = AppColors.tier1Heat,
    required this.statusText,
    required this.statusHighlight,
    required this.minMaxText,
    required this.gaugeProgress,
    required this.gaugeCenterText,
    required this.gaugeSubText,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return ExecutiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      glowColor: glowColor,
      reducedMotion: reducedMotion,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row + rapid-rise badge + open modal icon
          Row(
            children: [
              Icon(icon, size: 15, color: accentColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardTitle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (hasData && isRapidRise) ...[
                Container(
                  margin: const EdgeInsets.only(right: 7),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: rapidColor.withValues(alpha: p.isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color:
                          rapidColor.withValues(alpha: p.isDark ? 0.50 : 0.42),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.trending_up_rounded,
                        size: 11,
                        color: p.isDark ? rapidColor : const Color(0xFFB45309),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Đang tăng nhanh',
                        style: AppTextStyles.sans(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color:
                              p.isDark ? rapidColor : const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Tooltip(
                message: 'Mở biểu đồ chi tiết',
                child: Icon(
                  Icons.open_in_full_rounded,
                  size: 13.5,
                  color: p.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Left value + velocity + Right Arc Gauge
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!hasData && isConnected) ...[
                      ShimmerBox(
                        width: 82,
                        height: 28,
                        radius: 6,
                        reducedMotion: reducedMotion,
                      ),
                      const SizedBox(height: 8),
                      ShimmerBox(
                        width: 112,
                        height: 11,
                        radius: 4,
                        reducedMotion: reducedMotion,
                      ),
                    ] else if (!hasData) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '--',
                            style: AppTextStyles.metricValue(
                              color: p.textMuted,
                              fontSize: 27,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            unitText,
                            style: AppTextStyles.metricUnit(
                              color: p.textMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Chưa có tín hiệu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle(
                          fontSize: 11,
                          color: p.textMuted,
                        ),
                      ),
                    ] else ...[
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: numericValue),
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        builder: (_, animatedVal, __) => Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                formatValue(animatedVal),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.metricValue(
                                  color: p.textPrimary,
                                  fontSize: 27,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              unitText,
                              style: AppTextStyles.metricUnit(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (velocityText != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          velocityText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.numeric(
                            fontSize: 10.5,
                            fontWeight: isRapidRise
                                ? FontWeight.w600
                                : FontWeight.w500,
                            height: 1.3,
                            color: isRapidRise
                                ? (p.isDark
                                    ? rapidColor
                                    : const Color(0xFFB45309))
                                : (velocityDirection > 0
                                    ? AppColors.tier1Heat
                                    : (velocityDirection < 0
                                        ? AppColors.tier0Safe
                                        : p.textMuted)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 11,
                          fontWeight:
                              statusHighlight ? FontWeight.w600 : FontWeight.w400,
                          color: statusHighlight ? accentColor : p.textSecondary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        minMaxText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.numeric(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w400,
                          color: p.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ArcGaugeWidget(
                progress: gaugeProgress,
                color: hasData ? accentColor : p.textMuted,
                centerLabel: gaugeCenterText,
                centerSubLabel: gaugeSubText,
                size: 72,
                strokeWidth: 6.5,
                glow: hasData,
                reducedMotion: reducedMotion,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExecutiveAiVisionCard extends StatelessWidget {
  final bool hasData;
  final bool isConnected;
  final bool isAlert;
  final int yoloClass;
  final String statusText;
  final double confidence;
  final int snapshotCount;
  final String? snapshotUrl;
  final Uint8List? snapshotBytes;
  final bool reducedMotion;
  final VoidCallback onOpenSnapshot;
  final VoidCallback onZoomThumbnail;

  const _ExecutiveAiVisionCard({
    required this.hasData,
    required this.isConnected,
    required this.isAlert,
    required this.yoloClass,
    required this.statusText,
    required this.confidence,
    required this.snapshotCount,
    required this.snapshotUrl,
    required this.snapshotBytes,
    required this.reducedMotion,
    required this.onOpenSnapshot,
    required this.onZoomThumbnail,
  });

  bool get _hasRealSnapshot =>
      (snapshotBytes != null && snapshotBytes!.isNotEmpty) ||
      (snapshotUrl != null && snapshotUrl!.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Color accentColor = !hasData
        ? p.textMuted
        : (isAlert ? AppColors.tier3Danger : AppColors.tier0Safe);

    return ExecutiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      glowColor: isAlert ? AppColors.tier3Danger : null,
      reducedMotion: reducedMotion,
      onTap: onOpenSnapshot,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isAlert
                    ? Icons.local_fire_department_rounded
                    : Icons.videocam_outlined,
                size: 15,
                color: accentColor,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'AI Vision',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.cardTitle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (hasData && isAlert && confidence > 0) ...[
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.tier3Danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: AppColors.tier3Danger.withValues(alpha: 0.42),
                    ),
                  ),
                  child: Text(
                    'Conf ${(confidence * 100).round()}%',
                    style: AppTextStyles.numeric(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: p.isDark
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
              Tooltip(
                message: 'Mở lịch sử ảnh snapshot',
                child: Icon(
                  Icons.photo_library_outlined,
                  size: 13.5,
                  color: p.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!hasData && isConnected) ...[
                      ShimmerBox(
                        width: 110,
                        height: 20,
                        radius: 6,
                        reducedMotion: reducedMotion,
                      ),
                      const SizedBox(height: 8),
                      ShimmerBox(
                        width: 96,
                        height: 11,
                        radius: 4,
                        reducedMotion: reducedMotion,
                      ),
                    ] else if (!hasData) ...[
                      Text(
                        'Chờ camera AI',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: p.textMuted,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Chưa có tín hiệu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle(
                          fontSize: 11,
                          color: p.textMuted,
                        ),
                      ),
                    ] else ...[
                      Text(
                        statusText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: isAlert ? accentColor : p.textPrimary,
                          height: 1.25,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _hasRealSnapshot
                            ? 'Bấm ảnh để phóng to'
                            : (snapshotCount > 0
                                ? '$snapshotCount snapshot · Nhấn để xem'
                                : 'Giám sát YOLOv8 realtime'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.sans(
                          fontSize: 11,
                          fontWeight:
                              isAlert ? FontWeight.w600 : FontWeight.w400,
                          color: isAlert ? accentColor : p.textSecondary,
                          height: 1.4,
                          tabularFigures: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // C1: Hiển thị trực tiếp ảnh snapshot mới nhất (Backend/AI Server đã vẽ sẵn bbox, KHÔNG chồng CustomPainter)
              _VisionSnapshotThumbnail(
                imageUrl: snapshotUrl,
                imageBytes: snapshotBytes,
                isAlert: isAlert,
                reducedMotion: reducedMotion,
                onTap: onZoomThumbnail,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VisionSnapshotThumbnail extends StatefulWidget {
  final String? imageUrl;
  final Uint8List? imageBytes;
  final bool isAlert;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _VisionSnapshotThumbnail({
    required this.imageUrl,
    required this.imageBytes,
    required this.isAlert,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_VisionSnapshotThumbnail> createState() =>
      _VisionSnapshotThumbnailState();
}

class _VisionSnapshotThumbnailState extends State<_VisionSnapshotThumbnail> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasBytes =
        widget.imageBytes != null && widget.imageBytes!.isNotEmpty;
    final hasUrl = widget.imageUrl != null && widget.imageUrl!.isNotEmpty;
    final hasImage = hasBytes || hasUrl;

    Widget content;
    if (hasBytes) {
      content = Image.memory(
        widget.imageBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    } else if (hasUrl) {
      content = Image.network(
        widget.imageUrl!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return ShimmerBox(
            width: 112,
            height: 70,
            radius: 0,
            reducedMotion: widget.reducedMotion,
          );
        },
        errorBuilder: (_, __, ___) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_outlined, size: 17, color: p.textMuted),
              const SizedBox(height: 2),
              Text(
                'Lỗi tải ảnh',
                style: AppTextStyles.subtitle(fontSize: 9, color: p.textMuted),
              ),
            ],
          ),
        ),
      );
    } else {
      content = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_camera_outlined, size: 18, color: p.textMuted),
            const SizedBox(height: 2),
            Text(
              'Chưa có ảnh',
              style: AppTextStyles.subtitle(fontSize: 9, color: p.textMuted),
            ),
          ],
        ),
      );
    }

    return Tooltip(
      message: hasImage
          ? 'Nhấn để xem ảnh snapshot phóng to'
          : 'Mở lịch sử ảnh snapshot',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: widget.reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 140),
            width: 112,
            height: 70,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.pageBg,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: widget.isAlert
                    ? AppColors.tier3Danger.withValues(alpha: 0.65)
                    : (_hovered ? p.accent : p.border),
                width: widget.isAlert ? 1.2 : 1.0,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                content,
                if (hasImage && _hovered)
                  Container(
                    color: Colors.black.withValues(alpha: 0.32),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.zoom_in_rounded,
                      size: 18,
                      color: Colors.white,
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
