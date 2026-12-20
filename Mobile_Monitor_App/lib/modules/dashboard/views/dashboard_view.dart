import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import '../widgets/combined_chart_and_logs_column.dart';
import '../widgets/dashboard_modals.dart';
import '../widgets/enterprise_controls.dart';
import '../widgets/settings_view.dart';
import '../widgets/snapshot_history_view.dart';
import '../widgets/status_and_metrics_column.dart';

/// Khung ứng dụng Sleek Dark Executive + Glowing Edge:
/// - Left Sidebar thu gọn được (Wordmark + Tổng quan / Lịch sử Snapshot / Cài đặt + Badge thiết bị)
/// - Topbar tối giản (Tiêu đề trang + Badge trạng thái Live/Demo/Mất kết nối + Icon Âm thanh / Theme / Cài đặt)
/// - AnimatedSwitcher 200ms fade giữa 3 trang
class DashboardView extends GetView<DashboardController> {
  const DashboardView({super.key});

  String _pageTitle(DashboardNavTab tab) {
    switch (tab) {
      case DashboardNavTab.overview:
        return 'Tổng quan giám sát';
      case DashboardNavTab.snapshots:
        return 'Lịch sử Snapshot';
      case DashboardNavTab.settings:
        return 'Cài đặt hệ thống';
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool showPersistentSidebar = constraints.maxWidth >= 960;
        final p = context.palette;

        return Scaffold(
          backgroundColor: p.pageBg,
          drawer: showPersistentSidebar
              ? null
              : Drawer(
                  width: 240,
                  backgroundColor: p.sidebarBg,
                  shape: const RoundedRectangleBorder(),
                  child: SafeArea(
                    child: _buildSidebarContent(
                      context,
                      collapsed: false,
                      isDrawer: true,
                    ),
                  ),
                ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showPersistentSidebar)
                Obx(() {
                  final collapsed = controller.sidebarCollapsed.value;
                  final reduced = controller.reducedMotion.value;
                  return AnimatedContainer(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    width: collapsed ? 70 : 224,
                    decoration: BoxDecoration(
                      color: p.sidebarBg,
                      border: Border(
                        right: BorderSide(color: p.border, width: 1),
                      ),
                    ),
                    child: _buildSidebarContent(
                      context,
                      collapsed: collapsed,
                      isDrawer: false,
                    ),
                  );
                }),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildTopbar(
                      context,
                      showMenuButton: !showPersistentSidebar,
                    ),
                    Expanded(
                      child: Obx(() {
                        final tab = controller.activeTab.value;
                        final reduced = controller.reducedMotion.value;
                        return AnimatedSwitcher(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          child: KeyedSubtree(
                            key: ValueKey(tab),
                            child: _buildTabContent(context, tab),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSidebarContent(
    BuildContext context, {
    required bool collapsed,
    required bool isDrawer,
  }) {
    final p = context.palette;
    return Obx(() {
      final active = controller.activeTab.value;
      final online = controller.isConnected.value;
      final demo = controller.isMockMode.value;
      final reduced = controller.reducedMotion.value;
      final snapCount = controller.snapshotHistory.length;
      final Color statusColor = online
          ? AppColors.tier0Safe
          : (demo ? p.accent : AppColors.waitingDot);

      void onSelect(DashboardNavTab tab) {
        controller.selectTab(tab);
        if (isDrawer) Navigator.of(context).pop();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Wordmark + collapse button
          Container(
            height: 58,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 10 : 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.divider, width: 1)),
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (collapsed)
                  GestureDetector(
                    onTap: controller.toggleSidebar,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: BrandWordmark(
                        statusColor: statusColor,
                        pulse: online || demo,
                        compact: true,
                        reducedMotion: reduced,
                      ),
                    ),
                  )
                else ...[
                  Expanded(
                    child: BrandWordmark(
                      statusColor: statusColor,
                      pulse: online || demo,
                      compact: false,
                      reducedMotion: reduced,
                    ),
                  ),
                  if (!isDrawer)
                    EnterpriseIconButton(
                      icon: Icons.keyboard_double_arrow_left_rounded,
                      tooltip: 'Thu gọn thanh điều hướng',
                      size: 28,
                      reducedMotion: reduced,
                      onTap: controller.toggleSidebar,
                    ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Navigation items
          Padding(
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 12),
            child: Column(
              children: [
                _SidebarNavItem(
                  icon: Icons.dashboard_outlined,
                  activeIcon: Icons.dashboard_rounded,
                  label: 'Tổng quan',
                  selected: active == DashboardNavTab.overview,
                  collapsed: collapsed,
                  reducedMotion: reduced,
                  onTap: () => onSelect(DashboardNavTab.overview),
                ),
                const SizedBox(height: 6),
                _SidebarNavItem(
                  icon: Icons.photo_library_outlined,
                  activeIcon: Icons.photo_library_rounded,
                  label: 'Lịch sử Snapshot',
                  badgeText: snapCount > 0 ? '$snapCount' : null,
                  selected: active == DashboardNavTab.snapshots,
                  collapsed: collapsed,
                  reducedMotion: reduced,
                  onTap: () => onSelect(DashboardNavTab.snapshots),
                ),
                const SizedBox(height: 6),
                _SidebarNavItem(
                  icon: Icons.tune_outlined,
                  activeIcon: Icons.tune_rounded,
                  label: 'Cài đặt',
                  selected: active == DashboardNavTab.settings,
                  collapsed: collapsed,
                  reducedMotion: reduced,
                  onTap: () => onSelect(DashboardNavTab.settings),
                ),
              ],
            ),
          ),

          const Spacer(),

          if (collapsed && !isDrawer)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Center(
                child: EnterpriseIconButton(
                  icon: Icons.keyboard_double_arrow_right_rounded,
                  tooltip: 'Mở rộng thanh điều hướng',
                  size: 30,
                  reducedMotion: reduced,
                  onTap: controller.toggleSidebar,
                ),
              ),
            ),

          // Bottom compact device badge
          Padding(
            padding: EdgeInsets.fromLTRB(
              collapsed ? 10 : 12,
              0,
              collapsed ? 10 : 12,
              14,
            ),
            child: Tooltip(
              message:
                  'Thiết bị ${controller.deviceId.value} · ${online ? "Đang trực tuyến" : (demo ? "Chế độ Demo" : "Đang chờ kết nối")}',
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: collapsed ? 0 : 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: p.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: p.border),
                ),
                child: collapsed
                    ? Center(
                        child: PulsingStatusDot(
                          color: statusColor,
                          size: 7,
                          pulse: (online || demo) && !reduced,
                        ),
                      )
                    : Row(
                        children: [
                          PulsingStatusDot(
                            color: statusColor,
                            size: 6.5,
                            pulse: (online || demo) && !reduced,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  controller.deviceId.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.mono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                                Text(
                                  online
                                      ? 'Online · UTC+7'
                                      : (demo ? 'Demo Mode' : 'Standby'),
                                  style: AppTextStyles.sans(
                                    fontSize: 10,
                                    color: p.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      );
    });
  }

  /// Topbar tối giản — KHÔNG chứa URL Cloudflare dài ngoằng
  Widget _buildTopbar(BuildContext context, {required bool showMenuButton}) {
    final p = context.palette;

    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: p.surfaceBg,
        border: Border(bottom: BorderSide(color: p.border, width: 1)),
      ),
      child: Obx(() {
        final tab = controller.activeTab.value;
        final online = controller.isConnected.value;
        final demo = controller.isMockMode.value;
        final soundOn = controller.soundEnabled.value;
        final isDark = controller.isDarkMode.value;
        final reduced = controller.reducedMotion.value;

        final String statusLabel =
            online ? 'Live' : (demo ? 'Demo' : 'Mất kết nối');
        final Color statusColor = online
            ? AppColors.tier0Safe
            : (demo ? p.accent : AppColors.offlineDot);

        return Row(
          children: [
            if (showMenuButton) ...[
              Builder(
                builder: (scaffoldCtx) => EnterpriseIconButton(
                  icon: Icons.menu_rounded,
                  tooltip: 'Mở menu điều hướng',
                  reducedMotion: reduced,
                  onTap: () => Scaffold.of(scaffoldCtx).openDrawer(),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      _pageTitle(tab),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.sans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                        letterSpacing: -0.25,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Cập nhật ${controller.lastUpdatedText}',
                    style: AppTextStyles.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),

            // Right compact control cluster: Status pill + Sound + Dark/Light + Settings
            GestureDetector(
              onTap: () => controller.selectTab(DashboardNavTab.settings),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: online
                      ? 'Đang nhận tín hiệu Live — Nhấn để mở Cài đặt'
                      : (demo
                          ? 'Đang chạy Demo — Nhấn để đổi nguồn dữ liệu'
                          : 'Chưa kết nối Backend — Nhấn để cấu hình trong Cài đặt'),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PulsingStatusDot(
                          color: statusColor,
                          size: 6,
                          pulse: (online || demo) && !reduced,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          statusLabel,
                          style: AppTextStyles.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            EnterpriseIconButton(
              icon: soundOn
                  ? Icons.volume_up_outlined
                  : Icons.volume_off_outlined,
              tooltip: soundOn ? 'Tắt âm thanh cảnh báo' : 'Bật âm thanh cảnh báo',
              active: soundOn,
              activeColor: p.accent,
              reducedMotion: reduced,
              onTap: controller.toggleSound,
            ),
            const SizedBox(width: 4),
            EnterpriseIconButton(
              icon: isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              tooltip: isDark ? 'Chuyển sang Light Mode' : 'Chuyển sang Dark Mode',
              reducedMotion: reduced,
              onTap: controller.toggleThemeMode,
            ),
            const SizedBox(width: 4),
            EnterpriseIconButton(
              icon: Icons.settings_outlined,
              tooltip: 'Cài đặt kết nối & hệ thống',
              active: tab == DashboardNavTab.settings,
              activeColor: p.accent,
              reducedMotion: reduced,
              onTap: () => controller.selectTab(DashboardNavTab.settings),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildTabContent(BuildContext context, DashboardNavTab tab) {
    switch (tab) {
      case DashboardNavTab.overview:
        return _buildOverviewPage(context);
      case DashboardNavTab.snapshots:
        return SnapshotHistoryView(controller: controller);
      case DashboardNavTab.settings:
        return SettingsView(controller: controller);
    }
  }

  /// Trang Tổng quan:
  /// - Desktop (>= 1140px & >= 700px): 2 cột vừa khít viewport (Trái 65%: Trạng thái + Lưới 2×2 Arc Gauge + Biểu đồ tổng hợp; Phải 35%: Nhật ký cảnh báo full-height)
  /// - Nhỏ hơn: Tự chuyển cuộn dọc mượt 1 cột
  Widget _buildOverviewPage(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isDesktopSplit =
            constraints.maxWidth >= 1140 && constraints.maxHeight >= 680;

        final statusAndGrid = StatusAndMetricsSection(
          controller: controller,
          onOpenTempModal: () => _openTempModal(context),
          onOpenHumidityModal: () => _openHumidityModal(context),
          onOpenGasModal: () => _openGasModal(context),
          onOpenVisionSnapshot: () =>
              controller.selectTab(DashboardNavTab.snapshots),
        );

        final alertLogsPanel = AlertLogsPanel(
          controller: controller,
          fillHeight: isDesktopSplit,
          onOpenSnapshotTab: () =>
              controller.selectTab(DashboardNavTab.snapshots),
          onOpenEventSnapshot: (ev) =>
              DashboardModals.showSnapshotPreviewModal(
            context,
            controller: controller,
            initialSnapshotId: ev.snapshotId,
          ),
        );

        if (isDesktopSplit) {
          return Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 65,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      statusAndGrid,
                      const SizedBox(height: 14),
                      Expanded(
                        child: CombinedChartCard(
                          controller: controller,
                          fillHeight: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 35,
                  child: alertLogsPanel,
                ),
              ],
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              statusAndGrid,
              const SizedBox(height: 14),
              CombinedChartCard(
                controller: controller,
                fillHeight: false,
              ),
              const SizedBox(height: 14),
              alertLogsPanel,
            ],
          ),
        );
      },
    );
  }

  void _openTempModal(BuildContext context) {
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
          ? AppColors.tier1Heat
          : AppColors.tier0Safe,
      lineColor: AppColors.tempColor,
      thresholdColor: AppColors.tier1Heat,
      thresholdValue: AppConstants.tempWarningThreshold,
      thresholdLegend: 'Mốc ${AppConstants.tempWarningThreshold.toInt()} °C',
      thresholdValueGetter: () => controller.tempThresholdC.value,
      thresholdLegendBuilder: (t) => 'Mốc ${t.toInt()} °C',
      minY: 20,
      maxY: 60,
      yInterval: 10,
      spotsGetter: () => controller.tempChartData.toList(),
    );
  }

  void _openHumidityModal(BuildContext context) {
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
          v >= 70.0 ? AppColors.tier1Heat : AppColors.humidityColor,
      lineColor: AppColors.humidityColor,
      thresholdColor: const Color(0xFF94A3B8),
      thresholdValue: 70.0,
      thresholdLegend: 'Mốc 70%',
      minY: 0,
      maxY: 100,
      yInterval: 25,
      spotsGetter: () => controller.humidityChartData.toList(),
    );
  }

  void _openGasModal(BuildContext context) {
    DashboardModals.showMetricModal(
      context,
      controller: controller,
      icon: Icons.air_outlined,
      title: 'Khí Gas / Khói',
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
          ? AppColors.tier3Danger
          : AppColors.gasColor,
      lineColor: AppColors.gasColor,
      thresholdColor: AppColors.tier2Early,
      thresholdValue: AppConstants.gasDisplayThreshold,
      thresholdLegend: 'Mốc ${AppConstants.gasDisplayThreshold.toInt()} ppm',
      thresholdValueGetter: () => controller.gasThresholdPpm.value,
      thresholdLegendBuilder: (t) => 'Mốc ${t.toInt()} ppm',
      minY: 0,
      maxY: 2000,
      yInterval: 500,
      spotsGetter: () => controller.gasChartData.toList(),
    );
  }
}

/// Mục điều hướng Sidebar với nền active bo góc mềm + vạch sáng mảnh bên trái
class _SidebarNavItem extends StatefulWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? badgeText;
  final bool selected;
  final bool collapsed;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.badgeText,
    required this.selected,
    required this.collapsed,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selected = widget.selected;
    final dur = widget.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);

    Widget item = MouseRegion(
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
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: dur,
            curve: Curves.easeOutCubic,
            height: 40,
            decoration: BoxDecoration(
              color: selected
                  ? p.navActiveBg
                  : (_hovered ? p.hoverSurface.withValues(alpha: 0.7) : Colors.transparent),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected
                    ? p.borderHover
                    : (_hovered ? p.border : Colors.transparent),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                // Vạch sáng mảnh bên trái khi active
                AnimatedContainer(
                  duration: dur,
                  width: 3,
                  height: selected ? 20 : 0,
                  decoration: BoxDecoration(
                    color: selected ? p.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: selected && p.isDark
                        ? [
                            BoxShadow(
                              color: p.accent.withValues(alpha: 0.65),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                ),
                SizedBox(width: widget.collapsed ? 12 : 11),
                Icon(
                  selected ? widget.activeIcon : widget.icon,
                  size: 18,
                  color: selected
                      ? p.textPrimary
                      : (_hovered ? p.textPrimary : p.textSecondary),
                ),
                if (!widget.collapsed) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.sans(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected
                            ? p.textPrimary
                            : (_hovered ? p.textPrimary : p.textSecondary),
                      ),
                    ),
                  ),
                  if (widget.badgeText != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.subtleSurface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(
                        widget.badgeText!,
                        style: AppTextStyles.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else
                    const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.collapsed) {
      item = Tooltip(message: widget.label, child: item);
    }
    return item;
  }
}
