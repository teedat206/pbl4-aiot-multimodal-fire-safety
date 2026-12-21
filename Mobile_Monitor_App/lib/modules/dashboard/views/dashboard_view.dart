import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/circular_theme_reveal.dart';
import '../controllers/dashboard_controller.dart';
import '../widgets/combined_chart_and_logs_column.dart';
import '../widgets/dashboard_modals.dart';
import '../widgets/enterprise_controls.dart';
import '../widgets/settings_view.dart';
import '../widgets/snapshot_history_view.dart';
import '../widgets/status_and_metrics_column.dart';

/// Khung ứng dụng Sleek Dark Executive + Glowing Edge:
/// - Left Sidebar thu gọn được (Wordmark + Tổng quan / Lịch sử Snapshot / Cài đặt + Badge thiết bị)
/// - Topbar tối giản (Tiêu đề trang + Badge Live/Demo + Icon Kiosk / Âm thanh / Theme / Phím tắt / Cài đặt)
/// - Chế độ Trình chiếu (Kiosk Mode - phím F) & Phím tắt toàn cục (F, Esc, M, D, Space, ?)
class DashboardView extends StatefulWidget {
  const DashboardView({super.key});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  final GlobalKey<CircularThemeRevealState> _revealKey =
      GlobalKey<CircularThemeRevealState>();
  final GlobalKey _themeBtnKey = GlobalKey();

  DashboardController get controller => Get.find<DashboardController>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    super.dispose();
  }

  Offset? _themeButtonGlobalCenter() {
    final renderObj = _themeBtnKey.currentContext?.findRenderObject();
    if (renderObj is RenderBox && renderObj.hasSize) {
      return renderObj.localToGlobal(renderObj.size.center(Offset.zero));
    }
    return null;
  }

  void _toggleThemeWithReveal({bool showToast = false}) {
    final reduced = controller.reducedMotion.value ||
        MediaQuery.disableAnimationsOf(context);
    final nextDark = !controller.isDarkMode.value;
    void apply() {
      controller.setDarkMode(nextDark);
      if (showToast) {
        controller.showShortcutToast(
          nextDark ? 'Giao diện: Dark Mode' : 'Giao diện: Light Mode',
        );
      }
    }

    final revealState = _revealKey.currentState;
    if (revealState == null || reduced) {
      apply();
      return;
    }
    revealState.switchTheme(
      globalOrigin: _themeButtonGlobalCenter(),
      reducedMotion: reduced,
      targetBgColor:
          nextDark ? AppPalette.dark.pageBg : AppPalette.light.pageBg,
      toDark: nextDark,
      onApplyTheme: apply,
    );
  }

  /// Kiểm tra con trỏ đang nằm trong ô nhập liệu (`EditableText` / `TextField`)
  /// để tuyệt đối KHÔNG kích hoạt phím tắt khi người dùng đang gõ URL hoặc dữ liệu.
  bool _isTypingInEditable() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    if (event is! KeyDownEvent) return false;
    if (!Get.isRegistered<DashboardController>()) return false;

    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed) {
      return false;
    }

    // Chống xung đột nhập liệu tuyệt đối khi đang focus TextField / EditableText
    if (_isTypingInEditable()) return false;

    final nav = Navigator.maybeOf(context);
    final bool hasOpenModal = nav != null && nav.canPop();

    // Esc: chỉ thoát Kiosk Mode khi không có modal nào đang mở
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (hasOpenModal) return false;
      if (controller.isKioskMode.value) {
        controller.exitKioskMode();
        return true;
      }
      return false;
    }

    // Không kích phím tắt nền khi đang mở hộp thoại/modal
    if (hasOpenModal) return false;

    final key = event.logicalKey;

    // F: Bật / Tắt Chế độ Trình chiếu (Kiosk Mode)
    if (key == LogicalKeyboardKey.keyF) {
      controller.toggleKioskMode();
      return true;
    }

    // M: Tắt / Bật nhanh âm thanh còi cảnh báo + toast phản hồi
    if (key == LogicalKeyboardKey.keyM) {
      final nextOn = !controller.soundEnabled.value;
      controller.toggleSound();
      controller.showShortcutToast(nextOn ? 'Âm thanh: Bật' : 'Âm thanh: Tắt');
      return true;
    }

    // D: Chuyển nhanh Dark Mode <-> Light Mode (kèm Circular Reveal nếu không Reduced Motion)
    if (key == LogicalKeyboardKey.keyD) {
      _toggleThemeWithReveal(showToast: true);
      return true;
    }

    // Space: Tạm dừng / Tiếp tục Biểu đồ tổng hợp
    if (key == LogicalKeyboardKey.space) {
      controller.toggleChartPause();
      controller.showShortcutToast(
        controller.isChartPaused.value
            ? 'Biểu đồ: Đã tạm dừng'
            : 'Biểu đồ: Tiếp tục trực tiếp',
      );
      return true;
    }

    // ?: Mở modal tra cứu phím tắt
    final bool isQuestionMark = event.character == '?' ||
        (key == LogicalKeyboardKey.slash && kb.isShiftPressed) ||
        key == LogicalKeyboardKey.question;
    if (isQuestionMark) {
      DashboardModals.showShortcutsHelpModal(context, controller: controller);
      return true;
    }

    return false;
  }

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
    return CircularThemeReveal(
      key: _revealKey,
      duration: CircularThemeReveal.defaultDuration,
      featherWidth: CircularThemeReveal.defaultFeatherWidth,
      child: Obx(() {
        final isDark = controller.isDarkMode.value;
        final isKiosk = controller.isKioskMode.value;
        final toastMsg = controller.shortcutToastText.value;
        final escalationMsg = controller.activeEscalationToast.value;
        final escalationTick = controller.escalationTriggerCounter.value;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);

        // Bọc Theme tức thì (không qua AnimatedTheme 200ms của GetMaterialApp)
        // để lớp giao diện phía dưới đổi màu ngay ở frame 0, lộ đường biên sóng tròn sắc nét.
        return Theme(
          data: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          child: Builder(
            builder: (context) {
              final p = context.palette;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final bool showPersistentSidebar =
                      !isKiosk && constraints.maxWidth >= 960;

                  final Widget mainContent = isKiosk
                      ? _buildOverviewPage(context, kioskMode: true)
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showPersistentSidebar)
                              Obx(() {
                                final collapsed =
                                    controller.sidebarCollapsed.value;
                                final red = controller.reducedMotion.value ||
                                    MediaQuery.disableAnimationsOf(context);
                                return AnimatedContainer(
                                  duration: red
                                      ? Duration.zero
                                      : const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  width: collapsed ? 70 : 224,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: p.sidebarBg,
                                      border: Border(
                                        right: BorderSide(
                                            color: p.border, width: 1),
                                      ),
                                    ),
                                    child: _buildSidebarContent(
                                      context,
                                      collapsed: collapsed,
                                      isDrawer: false,
                                    ),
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
                                    compactTopbar: constraints.maxWidth < 900,
                                  ),
                                  Expanded(
                                    child: Obx(() {
                                      final tab = controller.activeTab.value;
                                      final red =
                                          controller.reducedMotion.value ||
                                              MediaQuery.disableAnimationsOf(
                                                  context);
                                      return AnimatedSwitcher(
                                        duration: red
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
                        );

                  return Scaffold(
                    backgroundColor: p.pageBg,
                    drawer: (isKiosk || showPersistentSidebar)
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
              body: Stack(
                children: [
                  Positioned.fill(child: mainContent),

                  // B1: Viền đỏ mảnh sáng dịu 2 nhịp quanh màn hình khi leo thang T3/T4 (tắt khi Reduced Motion)
                  Positioned.fill(
                    child: _EscalationEdgeOverlay(
                      triggerCounter: escalationTick,
                      reducedMotion: reduced,
                    ),
                  ),

                  // B1: Toast thông báo leo thang ("Leo thang T2 → T3")
                  if (escalationMsg != null)
                    Positioned(
                      top: isKiosk ? 14 : 66,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: p.isDark
                                  ? const Color(0xF0251215)
                                  : const Color(0xF5FEF2F2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.tier3Danger
                                    .withValues(alpha: 0.72),
                                width: 1.2,
                              ),
                              boxShadow: p.cardShadow,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: AppColors.tier3Danger,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  escalationMsg,
                                  style: AppTextStyles.sans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: p.isDark
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFFB91C1C),
                                    tabularFigures: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Floating exit pill when in Kiosk Presentation Mode
                  if (isKiosk)
                    Positioned(
                      top: 12,
                      right: 16,
                      child: _KioskExitPill(
                        reducedMotion: reduced,
                        onExit: () => controller.exitKioskMode(),
                      ),
                    ),

                  // Compact shortcut feedback toast (M / D / Space / URL)
                  if (toastMsg != null)
                    Positioned(
                      bottom: 18,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: p.tooltipBg.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: p.tooltipBorder),
                              boxShadow: p.cardShadow,
                            ),
                            child: Text(
                              toastMsg,
                              style: AppTextStyles.sans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
                },
              );
            },
          ),
        );
      }),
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
                        isConnected: online,
                        isDemo: demo,
                        compact: true,
                      ),
                    ),
                  )
                else ...[
                  Expanded(
                    child: BrandWordmark(
                      isConnected: online,
                      isDemo: demo,
                      compact: false,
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
                        child: Text(
                          'S3',
                          style: AppTextStyles.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: p.textSecondary,
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.deviceId.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            online
                                ? 'Online · UTC+7'
                                : (demo ? 'Demo Mode' : 'Standby'),
                            style: AppTextStyles.subtitle(
                              fontSize: 10,
                              color: p.textMuted,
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

  /// Topbar tối giản — hiển thị D1 độ trễ dữ liệu, D2 đếm ngược kết nối lại + đổi URL nhanh, và nút Theme Circular Reveal
  Widget _buildTopbar(
    BuildContext context, {
    required bool showMenuButton,
    required bool compactTopbar,
  }) {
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
        final reconnecting = controller.isReconnecting.value;
        final countdown = controller.reconnectCountdownSec.value;
        final demo = controller.isMockMode.value;
        final soundOn = controller.soundEnabled.value;
        final isDark = controller.isDarkMode.value;
        final hasData = controller.hasData;
        final isStale = controller.isDataStale.value;
        final freshnessLabel = controller.dataFreshnessLabel;
        final reduced = controller.reducedMotion.value ||
            MediaQuery.disableAnimationsOf(context);

        final String statusLabel;
        if (online) {
          statusLabel = 'Live';
        } else if (demo) {
          statusLabel = 'Demo';
        } else if (reconnecting) {
          statusLabel = 'Đang kết nối lại…';
        } else if (countdown > 0) {
          statusLabel = compactTopbar
              ? 'Thử lại ${countdown}s…'
              : 'Mất kết nối · Thử lại sau ${countdown}s…';
        } else {
          statusLabel = 'Mất kết nối';
        }

        final Color statusColor = online
            ? AppColors.tier0Safe
            : (demo
                ? p.accent
                : (reconnecting ? AppColors.tier1Heat : AppColors.offlineDot));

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
                      style: AppTextStyles.pageTitle(color: p.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // D1: Chỉ báo độ trễ dữ liệu ("Cập nhật Xs trước" / cảnh báo vàng dịu "Dữ liệu cũ Xs trước")
                  Tooltip(
                    message: hasData
                        ? 'Gói dữ liệu gần nhất lúc ${controller.lastUpdatedText} · UTC+7'
                        : 'Chưa nhận được gói telemetry nào',
                    child: isStale
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.tier1Heat
                                  .withValues(alpha: p.isDark ? 0.14 : 0.12),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color:
                                    AppColors.tier1Heat.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              freshnessLabel,
                              style: AppTextStyles.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: p.isDark
                                    ? AppColors.tier1Heat
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          )
                        : Text(
                            freshnessLabel,
                            style: AppTextStyles.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: p.textSecondary,
                            ),
                          ),
                  ),
                ],
              ),
            ),

            // D2: Trạng thái kết nối + đếm ngược retry + nút "Thử ngay" / mở nhanh dialog đổi URL
            GestureDetector(
              onTap: () => DashboardModals.showQuickServerUrlModal(
                context,
                controller: controller,
              ),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: online
                      ? 'Đang kết nối ${controller.hostDisplayLabel} — Nhấn để đổi Server URL'
                      : (demo
                          ? 'Đang chạy Demo — Nhấn để đổi Server URL'
                          : 'Nhấn để đổi nhanh Server URL (trycloudflare.com)'),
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
                    child: Text(
                      statusLabel,
                      style: AppTextStyles.sans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                        tabularFigures: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!online && !demo && !compactTopbar) ...[
              const SizedBox(width: 6),
              EnterpriseButton(
                label: 'Thử ngay',
                icon: Icons.refresh_rounded,
                variant: EnterpriseButtonVariant.secondary,
                compact: true,
                reducedMotion: reduced,
                onTap: () => controller.retryConnectionNow(),
              ),
            ],
            const SizedBox(width: 8),
            EnterpriseIconButton(
              icon: Icons.present_to_all_outlined,
              tooltip: 'Chế độ trình chiếu / Kiosk Mode (F)',
              reducedMotion: reduced,
              onTap: () => controller.toggleKioskMode(),
            ),
            const SizedBox(width: 4),
            EnterpriseIconButton(
              icon: soundOn
                  ? Icons.volume_up_outlined
                  : Icons.volume_off_outlined,
              tooltip: soundOn
                  ? 'Tắt âm thanh cảnh báo (M)'
                  : 'Bật âm thanh cảnh báo (M)',
              active: soundOn,
              activeColor: p.accent,
              reducedMotion: reduced,
              onTap: controller.toggleSound,
            ),
            const SizedBox(width: 4),
            // Item 9: Nút đổi Dark/Light có hiệu ứng Circular Reveal + xoay/fade icon Sun/Moon
            _AnimatedThemeToggleButton(
              key: _themeBtnKey,
              isDark: isDark,
              reducedMotion: reduced,
              onTap: () => _toggleThemeWithReveal(),
            ),
            const SizedBox(width: 4),
            EnterpriseIconButton(
              icon: Icons.keyboard_outlined,
              tooltip: 'Phím tắt bàn phím (?)',
              reducedMotion: reduced,
              onTap: () => DashboardModals.showShortcutsHelpModal(
                context,
                controller: controller,
              ),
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
  /// - Desktop (>= 1140px & >= 680px): 2 cột vừa khít viewport:
  ///   + Trái: Trạng thái + Lưới 2×2 Arc Gauge (Rate-of-Rise) + Biểu đồ tổng hợp (Pause + Incident Markers)
  ///   + Phải: Nhật ký cảnh báo chiếm trọn chiều cao (căn bằng mép trên/dưới cột trái, cuộn nội bộ)
  /// - Chế độ Trình chiếu (Kiosk): ẩn Sidebar & Topbar, mở rộng tối đa cho máy chiếu 16:9
  /// - Màn hình nhỏ: tự chuyển cuộn dọc mượt 1 cột
  Widget _buildOverviewPage(BuildContext context, {bool kioskMode = false}) {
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
          onOpenQuickUrlModal: () => DashboardModals.showQuickServerUrlModal(
            context,
            controller: controller,
          ),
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
            padding: EdgeInsets.all(kioskMode ? 14 : 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: kioskMode ? 62 : 65,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      statusAndGrid,
                      const SizedBox(height: 12),
                      Expanded(
                        child: CombinedChartCard(
                          controller: controller,
                          fillHeight: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: kioskMode ? 38 : 35,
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
                        style: AppTextStyles.numeric(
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

/// Thanh pill nổi gọn ở góc trên phải khi ở Chế độ Trình chiếu (Kiosk Mode)
class _KioskExitPill extends StatefulWidget {
  final bool reducedMotion;
  final VoidCallback onExit;

  const _KioskExitPill({
    required this.reducedMotion,
    required this.onExit,
  });

  @override
  State<_KioskExitPill> createState() => _KioskExitPillState();
}

class _KioskExitPillState extends State<_KioskExitPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onExit,
        child: AnimatedContainer(
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.tooltipBg.withValues(alpha: _hovered ? 0.96 : 0.78),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _hovered ? p.accent.withValues(alpha: 0.7) : p.tooltipBorder,
            ),
            boxShadow: p.cardShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.present_to_all_rounded,
                size: 13.5,
                color: p.accent,
              ),
              const SizedBox(width: 7),
              Text(
                'Chế độ trình chiếu · Nhấn F hoặc Esc để thoát',
                style: AppTextStyles.sans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.close_rounded,
                size: 13.5,
                color: Color(0xFF9CA3AF),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút đổi Light Mode ↔ Dark Mode trên Topbar với xoay + fade nhẹ giữa Sun/Moon
/// (tức thì khi bật Reduced Motion).
class _AnimatedThemeToggleButton extends StatefulWidget {
  final bool isDark;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _AnimatedThemeToggleButton({
    super.key,
    required this.isDark,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_AnimatedThemeToggleButton> createState() =>
      _AnimatedThemeToggleButtonState();
}

class _AnimatedThemeToggleButtonState
    extends State<_AnimatedThemeToggleButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool? _lastIsDark;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool themeFlipped = _lastIsDark != null && _lastIsDark != p.isDark;
    _lastIsDark = p.isDark;
    final reduced =
        widget.reducedMotion || MediaQuery.disableAnimationsOf(context);
    final Color bgColor = _pressed
        ? p.hoverSurface
        : (_hovered ? p.subtleSurface : Colors.transparent);
    final Color borderColor =
        _hovered ? p.borderHover : p.border.withValues(alpha: 0.0);
    final Color iconColor = _hovered ? p.textPrimary : p.textSecondary;

    final Widget iconWidget = Icon(
      widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      key: ValueKey(widget.isDark),
      size: 17,
      color: iconColor,
    );

    return Tooltip(
      message: widget.isDark
          ? 'Chuyển sang Light Mode (D)'
          : 'Chuyển sang Dark Mode (D)',
      child: MouseRegion(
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
            scale: _pressed ? 0.92 : 1.0,
            duration:
                reduced ? Duration.zero : const Duration(milliseconds: 95),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: (reduced || themeFlipped)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: reduced
                  ? iconWidget
                  : AnimatedSwitcher(
                      duration: CircularThemeReveal.defaultDuration,
                      switchInCurve: CircularThemeReveal.revealCurve,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.82, end: 1.0)
                                .animate(animation),
                            child: RotationTransition(
                              turns: Tween<double>(begin: -0.16, end: 0.0)
                                  .animate(animation),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: iconWidget,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// B1: Overlay viền đỏ mảnh sáng dịu 2 nhịp quanh toàn màn hình khi leo thang lên T3/T4.
/// - Luôn bọc `IgnorePointer` để không bao giờ chặn thao tác chuột.
/// - Tắt hoàn toàn khi bật Reduced Motion (`reducedMotion || MediaQuery.disableAnimationsOf(context)`).
class _EscalationEdgeOverlay extends StatefulWidget {
  final int triggerCounter;
  final bool reducedMotion;

  const _EscalationEdgeOverlay({
    required this.triggerCounter,
    required this.reducedMotion,
  });

  @override
  State<_EscalationEdgeOverlay> createState() => _EscalationEdgeOverlayState();
}

class _EscalationEdgeOverlayState extends State<_EscalationEdgeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _lastSeenCounter = 0;

  @override
  void initState() {
    super.initState();
    _lastSeenCounter = widget.triggerCounter;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void didUpdateWidget(covariant _EscalationEdgeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.triggerCounter != _lastSeenCounter) {
      _lastSeenCounter = widget.triggerCounter;
      final reduced =
          widget.reducedMotion || MediaQuery.disableAnimationsOf(context);
      if (!reduced) {
        _ctrl.forward(from: 0.0);
      }
    }
    if (widget.reducedMotion && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reducedMotion || MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) {
            if (!_ctrl.isAnimating && _ctrl.value == 0.0) {
              return const SizedBox.shrink();
            }
            // 2 nhịp sóng sin mượt giảm biên độ dần về 0 trong 1.6s
            final t = _ctrl.value;
            final wave = math.sin(t * math.pi * 2.0).abs();
            final envelope = 1.0 - (t * 0.35);
            final alpha = (wave * envelope * 0.72).clamp(0.0, 0.72);
            if (alpha <= 0.01) return const SizedBox.shrink();

            return DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.tier3Danger.withValues(alpha: alpha),
                  width: 2.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        AppColors.tier3Danger.withValues(alpha: alpha * 0.28),
                    blurRadius: 18,
                    spreadRadius: -4,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
