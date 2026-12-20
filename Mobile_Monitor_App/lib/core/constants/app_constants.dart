import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class AppConstants {
  // ============================================================
  // SignalR, REST API & Camera Host Configuration
  // ============================================================
  static const String emulatorHost = '10.0.2.2';
  static const String localHost = 'localhost';
  static const String defaultLanHost = '192.168.1.100';
  static const int defaultBackendPort = 5122;
  static const int defaultCameraPort = 81;
  static const String signalrHubPath = '/hubs/firesafety';

  /// Cho phép nhập IP, host:port hoặc full URL (http/https/Cloudflare Tunnel)
  static String? customHost;

  /// Trạng thái chế độ Demo đã nạp từ localStorage khi khởi động (mặc định Live = false)
  static bool initialDemoMode = false;

  /// Chủ đề mặc định là Dark Mode (Sleek Dark Executive), lưu bền vững qua F5
  static bool initialDarkMode = true;

  /// Tùy chọn giảm chuyển động (Reduced Motion), lưu bền vững qua F5
  static bool initialReducedMotion = false;

  /// Âm lượng còi cảnh báo (0.0 – 1.0), lưu bền vững qua F5
  static double initialAlarmVolume = 0.8;

  /// Bật/tắt Web Notification API khi leo thang lên T3/T4, lưu bền vững qua F5
  static bool initialBrowserNotifications = false;

  /// Cho phép cấu hình URL Camera/Snapshot riêng (tùy chọn).
  /// Nếu để trống sẽ tự suy ra từ host hiện tại.
  static String? customCameraUrl;

  static String get defaultHost {
    if (kIsWeb) {
      final webHost = Uri.base.host.trim();
      if (webHost.isNotEmpty &&
          webHost != '0.0.0.0' &&
          !webHost.endsWith('.trycloudflare.com') &&
          !webHost.endsWith('.vercel.app')) {
        return webHost;
      }
      return localHost;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return emulatorHost;
    }
    return localHost;
  }

  static String get activeHost {
    final raw = customHost?.trim() ?? '';
    if (raw.isEmpty) {
      return defaultHost;
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      final parsed = Uri.tryParse(raw);
      if (parsed != null && parsed.host.isNotEmpty) {
        return parsed.host;
      }
    }
    return raw.split('/').first.split(':').first;
  }

  /// Base URL của Backend .NET (hỗ trợ cả LAN HTTP và Tunnel HTTPS)
  static String get apiBaseUrl {
    final raw = customHost?.trim() ?? '';
    if (raw.isEmpty) {
      return 'http://$defaultHost:$defaultBackendPort';
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw.replaceAll(RegExp(r'/+$'), '');
    }

    final clean = raw.replaceAll(RegExp(r'/+$'), '');
    if (clean.contains(':')) {
      return 'http://$clean';
    }
    return 'http://$clean:$defaultBackendPort';
  }

  // SignalR Backend URLs tham khảo
  static const String signalrUrlEmulator =
      'http://10.0.2.2:$defaultBackendPort$signalrHubPath';
  static const String signalrUrlLocal =
      'http://localhost:$defaultBackendPort$signalrHubPath';
  static const String signalrUrlLan =
      'http://192.168.1.100:$defaultBackendPort$signalrHubPath';

  /// URL SignalR Hub tự động (khớp FireSafetyHub: /hubs/firesafety)
  static String get signalrUrl => '$apiBaseUrl$signalrHubPath';

  /// REST API endpoints trên Backend .NET
  static String get healthUrl => '$apiBaseUrl/health';
  static String get latestTelemetryUrl => '$apiBaseUrl/api/telemetry/latest';
  static String recentTelemetryUrl([int count = 30]) =>
      '$apiBaseUrl/api/telemetry/recent?count=$count';
  static String get telemetryThresholdsUrl =>
      '$apiBaseUrl/api/telemetry/thresholds';

  /// Chuyển đổi đường dẫn ảnh snapshot tương đối từ Backend (vd `/api/snapshots/snap_...jpg`)
  /// thành URL tuyệt đối theo `apiBaseUrl` đang cấu hình (localhost / LAN / Tunnel).
  static String? resolveSnapshotUrl(String? rawUrl) {
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final cleanPath = trimmed.replaceFirst(RegExp(r'^/+'), '');
    return '$apiBaseUrl/$cleanPath';
  }

  /// Camera MJPEG Stream URL (dùng khi chọn chế độ Live MJPEG)
  static String get cameraStreamUrl {
    final cam = customCameraUrl?.trim() ?? '';
    if (cam.isNotEmpty) {
      return cam;
    }
    return 'http://$activeHost:$defaultCameraPort/stream';
  }

  /// Camera Snapshot URL (nhẹ, tối ưu cho Web trình duyệt)
  static String get cameraSnapshotUrl {
    final cam = customCameraUrl?.trim() ?? '';
    if (cam.isNotEmpty) {
      if (cam.endsWith('/stream')) {
        return '${cam.substring(0, cam.length - '/stream'.length)}/capture';
      }
      return cam;
    }
    return 'http://$activeHost:$defaultCameraPort/capture';
  }

  // ============================================================
  // SignalR Hub Events & Reconnection
  // ============================================================
  static const String receiveMethod = 'ReceiveTelemetry';
  static const String receiveAlertMethod = 'ReceiveAlert';
  static const List<int> reconnectDelays = [3000, 5000, 10000];

  // ============================================================
  // Ngưỡng cảnh báo cảm biến & AI (khớp hợp đồng Backend commit 4328237)
  // ============================================================
  static const double tempWarningThreshold = 40.0;
  static const double tempReleaseThreshold = 38.0;
  static const double tempAlarmThreshold = 60.0;

  /// Ngưỡng hiển thị mặc định trên thẻ & đường nét đứt modal Khí Gas/Khói (ppm).
  /// Ưu tiên đồng bộ động từ `ReceiveTelemetry` hoặc `GET /api/telemetry/thresholds`.
  static const double gasDisplayThreshold = 1500.0;
  static const double gasWarningThreshold = 1500.0;
  static const double gasAlarmThreshold = 1500.0;
  static const double smokeWarningThreshold = 80.0;
  static const double smokeAlarmThreshold = 100.0;
  static const double coWarningThreshold = 35.0;
  static const double coAlarmThreshold = 50.0;
  static const int aiAlarmMinClass = 3; // Class 3 (HIGH DANGER) & 4 (CRITICAL)
}
