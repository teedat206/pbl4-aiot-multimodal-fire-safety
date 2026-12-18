import 'package:flutter/foundation.dart' show kIsWeb;
import '../constants/app_constants.dart';
import 'app_storage_stub.dart'
    if (dart.library.js_interop) 'app_storage_web.dart' as storage;

/// Quản lý lưu/nạp bền vững cấu hình Backend URL và chế độ Demo qua F5 / mở lại tab.
class AppSettingsStorage {
  static const String backendBaseUrlKey = 'pbl4_backend_base_url';
  static const String demoModeKey = 'pbl4_demo_mode';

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

  /// Nạp cấu hình đã lưu (hoặc `?api=...`) TRƯỚC khi khởi tạo SignalR & runApp.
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

  static void clearForTest() {
    storage.storageClearAll();
    AppConstants.customHost = null;
    AppConstants.initialDemoMode = false;
  }
}
