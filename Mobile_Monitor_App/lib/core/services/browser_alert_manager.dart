import 'dart:async';

import 'browser_platform.dart';

/// Quản lý cảnh báo ngoài tab: Dynamic Tab Title + Web Notification (chỉ khi leo thang lên T3/T4).
/// Thuần logic (nhận [BrowserPlatform]) nên unit test được trên Dart VM.
class BrowserAlertManager {
  static const String defaultTitle = 'PBL4 Fire Safety Monitor';
  static const Duration titleFlipInterval = Duration(milliseconds: 1200);
  static const Duration notifyCooldown = Duration(seconds: 15);
  static const Duration staleEventWindow = Duration(seconds: 30);

  final BrowserPlatform platform;
  final DateTime Function() _clock;

  BrowserAlertManager(this.platform, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  Timer? _flipTimer;
  bool _flipPhase = false;
  int _lastLevel = 0;
  String _currentTitle = '';
  final Map<int, DateTime> _lastNotifiedAt = {};

  // Dữ liệu mới nhất để Timer luân phiên tiêu đề dùng lại
  double _temp = 0;
  double _gas = 0;
  int _level = 0;

  String get currentTitle => _currentTitle;
  bool get isFlipping => _flipTimer != null;

  // ─── Tiêu đề tab ────────────────────────────────────────────────────

  /// Tạo tiêu đề tab theo mức cảnh báo. `alternate` chỉ dùng cho T3/T4 (nhấp nháy).
  static String composeTitle({
    required bool hasData,
    required int level,
    required double temp,
    required double gas,
    bool alternate = false,
  }) {
    if (!hasData || level <= 0) return defaultTitle;
    if (level == 1) {
      return '[T1] ${temp.toStringAsFixed(1)}°C · PBL4 Monitor';
    }
    if (level == 2) {
      return '[T2] ${gas.toStringAsFixed(0)} ppm · PBL4 Monitor';
    }
    if (alternate) return '⚠️ KIỂM TRA NGAY · PBL4';
    final label = level >= 4 ? 'T4 BÁO CHÁY' : 'T3 NGUY HIỂM';
    return '🔴 [$label] ${temp.toStringAsFixed(0)}°C · ${gas.toStringAsFixed(0)} ppm';
  }

  void _applyTitle(String title) {
    if (title == _currentTitle) return;
    _currentTitle = title;
    platform.setDocumentTitle(title);
  }

  void _syncFlipTimer({required bool needFlip}) {
    if (needFlip) {
      if (_flipTimer != null) return;
      _flipPhase = false;
      _flipTimer = Timer.periodic(titleFlipInterval, (_) {
        _flipPhase = !_flipPhase;
        _applyTitle(composeTitle(
          hasData: true,
          level: _level,
          temp: _temp,
          gas: _gas,
          alternate: _flipPhase,
        ));
      });
    } else {
      _flipTimer?.cancel();
      _flipTimer = null;
      _flipPhase = false;
    }
  }

  // ─── Cập nhật trạng thái ────────────────────────────────────────────

  /// Gọi mỗi khi có telemetry mới (hoặc mất dữ liệu).
  /// [eventTime] là thời điểm của gói tin — gói quá cũ (nạp lịch sử) sẽ không bắn thông báo.
  void update({
    required bool hasData,
    required int level,
    required double temp,
    required double gas,
    required bool notificationsEnabled,
    DateTime? eventTime,
    bool reducedMotion = false,
  }) {
    final lv = level.clamp(0, 4);
    _temp = temp;
    _gas = gas;
    _level = hasData ? lv : 0;

    final needFlip = hasData && lv >= 3;
    _syncFlipTimer(needFlip: needFlip && !reducedMotion);
    _applyTitle(composeTitle(
      hasData: hasData,
      level: lv,
      temp: temp,
      gas: gas,
      alternate: needFlip && reducedMotion ? false : _flipPhase && needFlip,
    ));

    // Thông báo: chỉ khi LEO THANG lên T3/T4
    final prev = _lastLevel;
    _lastLevel = hasData ? lv : 0;
    if (!hasData || !notificationsEnabled) return;
    if (lv < 3 || lv <= prev) return;

    final now = _clock();
    final evTime = eventTime ?? now;
    if (now.difference(evTime).abs() > staleEventWindow) return;
    if (platform.notificationPermission != 'granted') return;

    final last = _lastNotifiedAt[lv];
    if (last != null && now.difference(last) < notifyCooldown) return;
    _lastNotifiedAt[lv] = now;

    platform.showNotification(
      notificationTitle(lv),
      notificationBody(temp: temp, gas: gas, time: evTime),
      tag: 'pbl4-fire-T$lv',
    );
  }

  static String notificationTitle(int level) {
    return level >= 4
        ? '🔥 PBL4 · T4 — BÁO ĐỘNG CHÁY'
        : '⚠️ PBL4 · T3 — NGUY HIỂM';
  }

  static String notificationBody({
    required double temp,
    required double gas,
    required DateTime time,
  }) {
    String two(int n) => n.toString().padLeft(2, '0');
    final t = time.toLocal();
    final hms = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    return 'Nhiệt độ ${temp.toStringAsFixed(1)} °C · Khí gas ${gas.toStringAsFixed(0)} ppm · $hms';
  }

  /// Gửi 1 thông báo thử (nút trong Cài đặt).
  bool sendTestNotification() {
    if (platform.notificationPermission != 'granted') return false;
    platform.showNotification(
      '✅ PBL4 · Thông báo trình duyệt đã sẵn sàng',
      'Bạn sẽ nhận thông báo khi hệ thống leo thang lên T3 / T4.',
      tag: 'pbl4-test',
    );
    return true;
  }

  /// Đặt lại về trạng thái ban đầu (mất dữ liệu, Demo bật/tắt…).
  void reset() {
    _syncFlipTimer(needFlip: false);
    _lastLevel = 0;
    _level = 0;
    _applyTitle(defaultTitle);
  }

  /// Khôi phục tiêu đề gốc & hủy timer.
  void dispose() {
    _syncFlipTimer(needFlip: false);
    _lastNotifiedAt.clear();
    _currentTitle = '';
    _applyTitle(defaultTitle);
  }
}
