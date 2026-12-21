import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/circular_theme_reveal.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

/// Trang Cài đặt gom toàn bộ cấu hình thành 4 nhóm gọn gàng:
/// 1. Kết nối & Nguồn dữ liệu
/// 2. Giao diện & Hiệu ứng
/// 3. Cảnh báo & Âm thanh
/// 4. Thiết bị & Hệ thống
class SettingsView extends StatefulWidget {
  final DashboardController controller;

  const SettingsView({
    super.key,
    required this.controller,
  });

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final TextEditingController _urlCtrl;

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

  void _copyEndpoint(String url, String label) {
    Clipboard.setData(ClipboardData(text: url));
    Get.snackbar(
      'Đã sao chép',
      '$label: $url',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppPalette.dark.tooltipBg,
      colorText: Colors.white,
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final reduced = widget.controller.reducedMotion.value ||
          MediaQuery.disableAnimationsOf(context);

      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final twoCols = constraints.maxWidth >= 820;
                final g1 = _buildConnectionGroup(context, reduced);
                final g2 = _buildAppearanceGroup(context, reduced);
                final g3 = _buildAlertsAudioGroup(context, reduced);
                final g4 = _buildSystemGroup(context, reduced);

                if (twoCols) {
                  return Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: g1),
                          const SizedBox(width: 16),
                          Expanded(child: g2),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: g3),
                          const SizedBox(width: 16),
                          Expanded(child: g4),
                        ],
                      ),
                    ],
                  );
                }

                return Column(
                  children: [
                    g1,
                    const SizedBox(height: 16),
                    g2,
                    const SizedBox(height: 16),
                    g3,
                    const SizedBox(height: 16),
                    g4,
                  ],
                );
              },
            ),
          ),
        ),
      );
    });
  }

  // ─── Nhóm 1: Kết nối & Nguồn dữ liệu ─────────────────────────────
  Widget _buildConnectionGroup(BuildContext context, bool reduced) {
    final p = context.palette;
    final ctrl = widget.controller;
    final online = ctrl.isConnected.value;
    final isDemo = ctrl.isMockMode.value;
    final checking = ctrl.isCheckingHealth.value;
    final healthMsg = ctrl.healthCheckResult.value;
    final healthOk = ctrl.healthCheckOk.value;

    return ExecutiveCard(
      padding: const EdgeInsets.all(18),
      reducedMotion: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            icon: Icons.hub_outlined,
            title: '1. Kết nối & Nguồn dữ liệu',
            subtitle: 'Cấu hình Backend .NET SignalR (tự lưu bền vững qua F5).',
          ),
          const SizedBox(height: 14),

          // Live status strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: online
                  ? AppColors.tier0Safe.withValues(alpha: 0.10)
                  : p.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: online
                    ? AppColors.tier0Safe.withValues(alpha: 0.35)
                    : p.border,
              ),
            ),
            child: Text(
              online
                  ? 'Đã kết nối · ${ctrl.hostDisplayLabel}'
                  : (isDemo
                      ? 'Đang chạy dữ liệu Demo (1s/nhịp)'
                      : 'Chưa kết nối · ${ctrl.hostDisplayLabel}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.sans(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: online ? AppColors.tier0Safe : p.textPrimary,
                tabularFigures: true,
              ),
            ),
          ),
          const SizedBox(height: 14),

          Text(
            'Backend Base URL',
            style: AppTextStyles.sans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _urlCtrl,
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

          // Presets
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
          const SizedBox(height: 12),

          // Action buttons: Lưu, Kiểm tra kết nối (/health), Kết nối lại
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              EnterpriseButton(
                label: 'Lưu & Kết nối',
                icon: Icons.check_rounded,
                variant: EnterpriseButtonVariant.primary,
                reducedMotion: reduced,
                onTap: () async {
                  final cleanUrl = _urlCtrl.text.trim();
                  await ctrl.updateServerHost(cleanUrl);
                  _urlCtrl.text = ctrl.serverHost.value;
                  Get.snackbar(
                    'Đã lưu cấu hình Backend',
                    'SignalR: ${AppConstants.signalrUrl}',
                    snackPosition: SnackPosition.BOTTOM,
                    backgroundColor: AppPalette.dark.tooltipBg,
                    colorText: Colors.white,
                    margin: const EdgeInsets.all(16),
                    duration: const Duration(seconds: 3),
                  );
                },
              ),
              EnterpriseButton(
                label: checking ? 'Đang ping...' : 'Kiểm tra kết nối',
                icon: Icons.speed_rounded,
                variant: EnterpriseButtonVariant.secondary,
                reducedMotion: reduced,
                onTap: checking
                    ? null
                    : () async {
                        final cleanUrl = _urlCtrl.text.trim();
                        if (cleanUrl.isNotEmpty &&
                            cleanUrl != ctrl.serverHost.value) {
                          await ctrl.updateServerHost(cleanUrl);
                          _urlCtrl.text = ctrl.serverHost.value;
                        }
                        await ctrl.runHealthCheck();
                      },
              ),
              EnterpriseButton(
                label: 'Kết nối lại',
                icon: Icons.refresh_rounded,
                variant: EnterpriseButtonVariant.secondary,
                reducedMotion: reduced,
                onTap: () => ctrl.reconnectNow(),
              ),
            ],
          ),

          if (healthMsg != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: (healthOk == true
                        ? AppColors.tier0Safe
                        : AppColors.tier3Danger)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: (healthOk == true
                          ? AppColors.tier0Safe
                          : AppColors.tier3Danger)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    healthOk == true
                        ? Icons.check_circle_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 15,
                    color: healthOk == true
                        ? AppColors.tier0Safe
                        : AppColors.tier3Danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      healthMsg,
                      style: AppTextStyles.sans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: healthOk == true
                            ? AppColors.tier0Safe
                            : AppColors.tier3Danger,
                        tabularFigures: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          Divider(height: 1, color: p.divider),
          const SizedBox(height: 12),

          // Live <-> Demo toggle
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chế độ mô phỏng (Demo)',
                      style: AppTextStyles.sans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tự động tắt khi nhận gói ReceiveTelemetry thật từ SignalR.',
                      style: AppTextStyles.sans(
                        fontSize: 11,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isDemo,
                activeTrackColor: p.accent,
                onChanged: ctrl.setDemoMode,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Nhóm 2: Giao diện & Hiệu ứng ────────────────────────────────
  Widget _buildAppearanceGroup(BuildContext context, bool reduced) {
    final p = context.palette;
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode.value;

    return ExecutiveCard(
      padding: const EdgeInsets.all(18),
      reducedMotion: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            icon: Icons.palette_outlined,
            title: '2. Giao diện & Hiệu ứng',
            subtitle:
                'Chuyển chủ đề sáng/tối mép mờ mềm 550ms và tùy chỉnh mức độ chuyển động (60fps).',
          ),
          const SizedBox(height: 14),

          Text(
            'Chủ đề hiển thị',
            style: AppTextStyles.sans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ThemeOptionCard(
                  label: 'Tối (Dark)',
                  subtitle: 'Sleek Dark Executive',
                  icon: Icons.dark_mode_outlined,
                  selected: isDark,
                  reducedMotion: reduced,
                  onTapWithOrigin: (origin) {
                    if (isDark) return;
                    final reveal = CircularThemeReveal.maybeOf(context);
                    if (reveal == null || reduced) {
                      ctrl.setDarkMode(true);
                    } else {
                      reveal.switchTheme(
                        globalOrigin: origin,
                        reducedMotion: reduced,
                        targetBgColor: AppPalette.dark.pageBg,
                        toDark: true,
                        onApplyTheme: () => ctrl.setDarkMode(true),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeOptionCard(
                  label: 'Sáng (Light)',
                  subtitle: 'Sạch, tương phản cao',
                  icon: Icons.light_mode_outlined,
                  selected: !isDark,
                  reducedMotion: reduced,
                  onTapWithOrigin: (origin) {
                    if (!isDark) return;
                    final reveal = CircularThemeReveal.maybeOf(context);
                    if (reveal == null || reduced) {
                      ctrl.setDarkMode(false);
                    } else {
                      reveal.switchTheme(
                        globalOrigin: origin,
                        reducedMotion: reduced,
                        targetBgColor: AppPalette.light.pageBg,
                        toDark: false,
                        onApplyTheme: () => ctrl.setDarkMode(false),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: p.divider),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Giảm hiệu ứng chuyển động (Reduced Motion)',
                      style: AppTextStyles.sans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tắt hoạt ảnh chuyển tiếp, pulse và shimmer để tối ưu trình chiếu/tiết kiệm pin.',
                      style: AppTextStyles.sans(
                        fontSize: 11,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: reduced,
                activeTrackColor: p.accent,
                onChanged: ctrl.setReducedMotion,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Nhóm 3: Cảnh báo & Âm thanh ─────────────────────────────────
  Widget _buildAlertsAudioGroup(BuildContext context, bool reduced) {
    final p = context.palette;
    final ctrl = widget.controller;
    final soundOn = ctrl.soundEnabled.value;
    final vol = ctrl.alarmVolume.value;
    final tempThr = ctrl.tempThresholdC.value;
    final gasThr = ctrl.gasThresholdPpm.value;
    final notifEnabled = ctrl.browserNotificationsEnabled.value;
    final notifPerm = ctrl.notificationPermission.value;
    final notifSupported = ctrl.browserNotificationsSupported;

    String permLabel;
    Color permColor;
    switch (notifPerm) {
      case 'granted':
        permLabel = 'Đã cấp quyền';
        permColor = AppColors.tier0Safe;
        break;
      case 'denied':
        permLabel = 'Bị chặn';
        permColor = AppColors.tier3Danger;
        break;
      case 'default':
        permLabel = 'Chưa cấp quyền';
        permColor = AppColors.tier1Heat;
        break;
      default:
        permLabel = 'Không hỗ trợ';
        permColor = p.textMuted;
        break;
    }

    return ExecutiveCard(
      padding: const EdgeInsets.all(18),
      reducedMotion: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            icon: Icons.notifications_active_outlined,
            title: '3. Cảnh báo & Âm thanh',
            subtitle: 'Điều khiển còi báo động và đối chiếu ngưỡng đồng bộ từ Backend.',
          ),
          const SizedBox(height: 14),

          // Toggle sound
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bật âm thanh còi cảnh báo',
                  style: AppTextStyles.sans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              Switch.adaptive(
                value: soundOn,
                activeTrackColor: p.accent,
                onChanged: (_) => ctrl.toggleSound(),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Volume slider
          Row(
            children: [
              Icon(
                soundOn ? Icons.volume_up_outlined : Icons.volume_off_outlined,
                size: 16,
                color: p.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                'Âm lượng',
                style: AppTextStyles.sans(
                  fontSize: 12,
                  color: p.textSecondary,
                ),
              ),
              Expanded(
                child: Slider(
                  value: vol,
                  min: 0.0,
                  max: 1.0,
                  divisions: 20,
                  activeColor: p.accent,
                  inactiveColor: p.borderHover,
                  onChanged: soundOn ? (v) => ctrl.setAlarmVolume(v) : null,
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  '${(vol * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: AppTextStyles.numeric(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              EnterpriseButton(
                label: 'Nghe thử còi',
                icon: Icons.play_arrow_rounded,
                variant: EnterpriseButtonVariant.secondary,
                compact: true,
                reducedMotion: reduced,
                onTap: soundOn ? ctrl.previewAlarm : null,
              ),
              if (ctrl.isAlarmPlaying.value)
                EnterpriseButton(
                  label: 'Tắt còi đang kêu',
                  icon: Icons.stop_rounded,
                  variant: EnterpriseButtonVariant.danger,
                  compact: true,
                  reducedMotion: reduced,
                  onTap: ctrl.stopAlarm,
                ),
              EnterpriseButton(
                label: 'Xóa nhật ký tạm thời',
                icon: Icons.delete_sweep_outlined,
                variant: EnterpriseButtonVariant.danger,
                compact: true,
                reducedMotion: reduced,
                onTap: () {
                  ctrl.clearTemporaryLogs();
                  Get.snackbar(
                    'Đã dọn nhật ký',
                    'Đã xóa nhật ký cảnh báo và snapshot tạm trên trình duyệt.',
                    snackPosition: SnackPosition.BOTTOM,
                    backgroundColor: AppPalette.dark.tooltipBg,
                    colorText: Colors.white,
                    margin: const EdgeInsets.all(16),
                    duration: const Duration(seconds: 2),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: p.divider),
          const SizedBox(height: 12),

          // Web Notification API (T3/T4 out-of-tab alert)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Thông báo trình duyệt (T3/T4)',
                            style: AppTextStyles.sans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: permColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: permColor.withValues(alpha: 0.40),
                            ),
                          ),
                          child: Text(
                            permLabel,
                            style: AppTextStyles.sans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: permColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      notifPerm == 'denied'
                          ? 'Quyền đang bị chặn — hãy bật lại Thông báo trên thanh địa chỉ trình duyệt.'
                          : 'Bắn thông báo ngoài tab khi mức cảnh báo leo thang lên T3 hoặc T4 (giãn cách 15 giây).',
                      style: AppTextStyles.sans(
                        fontSize: 11,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: notifEnabled,
                activeTrackColor: p.accent,
                onChanged: notifSupported
                    ? (val) => ctrl.setBrowserNotificationsEnabled(val)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (notifSupported && notifPerm == 'default')
                EnterpriseButton(
                  label: 'Xin quyền thông báo',
                  icon: Icons.notifications_outlined,
                  variant: EnterpriseButtonVariant.accentTint,
                  compact: true,
                  reducedMotion: reduced,
                  onTap: () async {
                    await ctrl.requestNotificationPermission();
                  },
                ),
              if (notifSupported && notifPerm == 'granted')
                EnterpriseButton(
                  label: 'Gửi thử thông báo',
                  icon: Icons.send_outlined,
                  variant: EnterpriseButtonVariant.secondary,
                  compact: true,
                  reducedMotion: reduced,
                  onTap: () {
                    ctrl.sendTestBrowserNotification();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Read-only table of Backend-synced thresholds
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ngưỡng đồng bộ từ Backend (Read-only)',
                  style: AppTextStyles.cardTitle(
                    color: p.textPrimary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                _kvRow(context, 'Nhiệt độ kích hoạt (T1)', '${tempThr.toInt()} °C'),
                const SizedBox(height: 5),
                _kvRow(
                  context,
                  'Nhiệt độ hạ ngưỡng (Release)',
                  '${AppConstants.tempReleaseThreshold.toInt()} °C',
                ),
                const SizedBox(height: 5),
                _kvRow(context, 'Khí Gas / Khói (T2+)', '${gasThr.toInt()} ppm'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Nhóm 4: Thiết bị & Hệ thống ─────────────────────────────────
  Widget _buildSystemGroup(BuildContext context, bool reduced) {
    final p = context.palette;
    final ctrl = widget.controller;

    return ExecutiveCard(
      padding: const EdgeInsets.all(18),
      reducedMotion: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            context,
            icon: Icons.memory_rounded,
            title: '4. Thiết bị & Hệ thống',
            subtitle: 'Thông tin nút cảm biến AIoT và endpoint kiểm tra nhanh.',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                _kvRow(context, 'Dự án', 'PBL4 Fire Safety Monitor'),
                const SizedBox(height: 7),
                _kvRow(
                  context,
                  'Mã thiết bị',
                  ctrl.deviceId.value,
                  isTechnical: true,
                ),
                const SizedBox(height: 7),
                _kvRow(
                  context,
                  'SignalR Hub',
                  AppConstants.signalrHubPath,
                  isTechnical: true,
                ),
                const SizedBox(height: 7),
                _kvRow(context, 'Múi giờ hiển thị', 'UTC+7 (Giờ Việt Nam)'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Endpoint kiểm tra nhanh',
            style: AppTextStyles.sans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          _endpointTile(
            context,
            label: 'Health Check',
            url: AppConstants.healthUrl,
            reducedMotion: reduced,
          ),
          const SizedBox(height: 8),
          _endpointTile(
            context,
            label: 'Thresholds Contract',
            url: AppConstants.telemetryThresholdsUrl,
            reducedMotion: reduced,
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: p.subtleSurface,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: p.border),
          ),
          child: Icon(icon, size: 17, color: p.accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.cardTitle(
                  color: p.textPrimary,
                  fontSize: 14,
                ),
              ),
              Text(
                subtitle,
                style: AppTextStyles.subtitle(
                  fontSize: 11.5,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kvRow(
    BuildContext context,
    String label,
    String value, {
    bool isTechnical = false,
  }) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.subtitle(
              fontSize: 11.5,
              color: p.textSecondary,
            ),
          ),
        ),
        Text(
          value,
          style: isTechnical
              ? AppTextStyles.mono(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: p.textPrimary,
                )
              : AppTextStyles.numeric(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
        ),
      ],
    );
  }

  Widget _endpointTile(
    BuildContext context, {
    required String label,
    required String url,
    required bool reducedMotion,
  }) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: p.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.sans(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          EnterpriseIconButton(
            icon: Icons.copy_rounded,
            tooltip: 'Sao chép $label',
            size: 30,
            reducedMotion: reducedMotion,
            onTap: () => _copyEndpoint(url, label),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionCard extends StatefulWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool reducedMotion;
  final void Function(Offset? globalOrigin) onTapWithOrigin;

  const _ThemeOptionCard({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.reducedMotion,
    required this.onTapWithOrigin,
  });

  @override
  State<_ThemeOptionCard> createState() => _ThemeOptionCardState();
}

class _ThemeOptionCardState extends State<_ThemeOptionCard> {
  bool _hovered = false;
  bool _pressed = false;
  bool? _lastIsDark;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool themeFlipped = _lastIsDark != null && _lastIsDark != p.isDark;
    _lastIsDark = p.isDark;
    final bool reduced =
        widget.reducedMotion || MediaQuery.disableAnimationsOf(context);

    final Color bgColor;
    if (_pressed) {
      bgColor = widget.selected
          ? p.accent.withValues(alpha: 0.18)
          : p.accent.withValues(alpha: 0.09);
    } else if (widget.selected) {
      bgColor = p.accent.withValues(alpha: _hovered ? 0.15 : 0.12);
    } else if (_hovered) {
      bgColor = p.hoverSurface;
    } else {
      bgColor = p.subtleSurface;
    }

    final Color borderColor = widget.selected
        ? p.accent
        : (_pressed
            ? p.accent.withValues(alpha: 0.6)
            : (_hovered ? p.borderHover : p.border));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (details) {
          setState(() => _pressed = false);
          widget.onTapWithOrigin(details.globalPosition);
        },
        child: AnimatedScale(
          scale: _pressed ? 0.972 : 1.0,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 105),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: (reduced || themeFlipped)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: borderColor,
                width: widget.selected ? 1.3 : 1,
              ),
            ),
            child: Row(
              children: [
                AnimatedScale(
                  scale: _pressed
                      ? 0.90
                      : ((widget.selected || _hovered) ? 1.06 : 1.0),
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    widget.icon,
                    size: 18,
                    color: (widget.selected || _pressed)
                        ? p.accent
                        : (_hovered ? p.textPrimary : p.textSecondary),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        style: AppTextStyles.sans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.subtitle(
                          fontSize: 10.5,
                          color: p.textSecondary,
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
    );
  }
}
