import 'package:flutter/foundation.dart' show kIsWeb;
import '../constants/app_constants.dart';
import 'app_storage_stub.dart'
    if (dart.library.js_interop) 'app_storage_web.dart' as storage;

/// Quản lý lưu/nạp bền vững cấu hình Backend URL, chế độ Demo, Dark/Light Mode,
/// Reduced Motion và âm lượng còi qua F5 / mở lại tab.
class AppSettingsStorage {
  static const String backendBaseUrlKey = 'pbl4_backend_base_url';
  static const String demoModeKey = 'pbl4_demo_mode';
  static const String themeModeKey = 'pbl4_theme_mode';
  static const String reducedMotionKey = 'pbl4_reduced_motion';
  static const String alarmVolumeKey = 'pbl4_alarm_volume';
  static const String browserNotificationsKey = 'pbl4_browser_notifications';

  /// Chuẩn hóa Base URL: bỏ khoảng trắng và cắt mọi dấu `/` thừa ở cuối.
  static String normalizeBaseUrl(String raw) {
    return raw.trim().replaceAll(RegExp(r'/+$'), '');
  }

  /// Đọc tham số `?api=...` trước dấu `#` trên URL trình duyệt (nếu có).
  static String? readBackendUrlFromQuery([Uri? uri]) {
    final targetUri = uri ?? (kIsWeb ? Uri.base : null);
    if (targetUri == null) return null;
    final raw = targetUri.queryParameters['api'];
    if (raw == null) return null;
    final normalized = normalizeBaseUrl(raw);
    return normalized.isEmpty ? null : normalized;
  }

  /// Nạp toàn bộ cấu hình đã lưu (hoặc `?api=...`) TRƯỚC khi khởi tạo SignalR & runApp.
  static Future<void> hydrateOnStartup({Uri? currentUri}) async {
    final queryUrl = readBackendUrlFromQuery(currentUri);
    if (queryUrl != null) {
      AppConstants.customHost = queryUrl;
      saveBackendUrl(queryUrl);
    } else {
      final savedUrl = readSavedBackendUrl();
      if (savedUrl != null) {
        AppConstants.customHost = savedUrl;
      }
    }

    AppConstants.initialDemoMode = readSavedDemoMode();
    AppConstants.initialDarkMode = readSavedDarkMode();
    AppConstants.initialReducedMotion = readSavedReducedMotion();
    AppConstants.initialAlarmVolume = readSavedAlarmVolume();
    AppConstants.initialBrowserNotifications =
        readSavedBrowserNotifications();
  }

  static String? readSavedBackendUrl() {
    final raw = storage.storageRead(backendBaseUrlKey);
    if (raw == null) return null;
    final normalized = normalizeBaseUrl(raw);
    return normalized.isEmpty ? null : normalized;
  }

  static void saveBackendUrl(String? url) {
    final normalized = url == null ? '' : normalizeBaseUrl(url);
    if (normalized.isEmpty) {
      storage.storageDelete(backendBaseUrlKey);
    } else {
      storage.storageWrite(backendBaseUrlKey, normalized);
    }
  }

  static bool readSavedDemoMode() {
    final raw = storage.storageRead(demoModeKey);
    return raw == 'true';
  }

  static void saveDemoMode(bool enabled) {
    storage.storageWrite(demoModeKey, enabled ? 'true' : 'false');
  }

  /// Dark Mode là mặc định (`true`) trừ khi người dùng chủ động chọn `'light'`.
  static bool readSavedDarkMode() {
    final raw = storage.storageRead(themeModeKey);
    if (raw == 'light') return false;
    return true;
  }

  static void saveDarkMode(bool isDark) {
    storage.storageWrite(themeModeKey, isDark ? 'dark' : 'light');
  }

  static bool readSavedReducedMotion() {
    final raw = storage.storageRead(reducedMotionKey);
    return raw == 'true';
  }

  static void saveReducedMotion(bool enabled) {
    storage.storageWrite(reducedMotionKey, enabled ? 'true' : 'false');
  }

  static double readSavedAlarmVolume() {
    final raw = storage.storageRead(alarmVolumeKey);
    if (raw == null) return 0.8;
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) return 0.8;
    return parsed.clamp(0.0, 1.0);
  }

  static void saveAlarmVolume(double volume) {
    storage.storageWrite(
      alarmVolumeKey,
      volume.clamp(0.0, 1.0).toStringAsFixed(2),
    );
  }

  static bool readSavedBrowserNotifications() {
    final raw = storage.storageRead(browserNotificationsKey);
    return raw == 'true';
  }

  static void saveBrowserNotifications(bool enabled) {
    storage.storageWrite(browserNotificationsKey, enabled ? 'true' : 'false');
  }

  static void clearForTest() {
    storage.storageClearAll();
    AppConstants.customHost = null;
    AppConstants.initialDemoMode = false;
    AppConstants.initialDarkMode = true;
    AppConstants.initialReducedMotion = false;
    AppConstants.initialAlarmVolume = 0.8;
    AppConstants.initialBrowserNotifications = false;
  }
}
