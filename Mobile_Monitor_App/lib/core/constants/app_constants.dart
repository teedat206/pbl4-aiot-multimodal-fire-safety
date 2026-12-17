import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class AppConstants {
  // ============================================================
  // SignalR & Camera Host Configuration
  // ============================================================
  static const String emulatorHost = '10.0.2.2';
  static const String localHost = 'localhost';
  static const String defaultLanHost = '192.168.1.100';

  /// Cho phép đổi IP Backend/Camera trực tiếp trong App khi chạy máy thật qua LAN
  static String? customHost;

  static String get activeHost {
    if (customHost != null && customHost!.trim().isNotEmpty) {
      return customHost!.trim();
    }
    if (kIsWeb) {
      return localHost;
    }
    if (Platform.isAndroid) {
      return emulatorHost;
    }
    return localHost;
  }

  // SignalR Backend URLs
  static const String signalrUrlEmulator = 'http://10.0.2.2:5000/hubs/telemetry';
  static const String signalrUrlLocal = 'http://localhost:5000/hubs/telemetry';
  static const String signalrUrlLan = 'http://192.168.1.100:5000/hubs/telemetry';

  /// URL TỰ ĐỘNG: Nhận diện môi trường hoặc dùng host đã cấu hình
  static String get signalrUrl => 'http://$activeHost:5000/hubs/telemetry';

  /// Camera MJPEG Stream URL
  static String get cameraStreamUrl => 'http://$activeHost:81/stream';

  // ============================================================
  // SignalR Hub Events & Reconnection
  // ============================================================
  static const String receiveMethod = 'ReceiveTelemetry';
  static const List<int> reconnectDelays = [3000, 5000, 10000];

  // ============================================================
  // Ngưỡng cảnh báo cảm biến & AI
  // ============================================================
  static const double tempWarningThreshold = 45.0;
  static const double tempAlarmThreshold = 60.0;
  static const double gasWarningThreshold = 300.0;
  static const double gasAlarmThreshold = 400.0;
  static const double smokeWarningThreshold = 80.0;
  static const double smokeAlarmThreshold = 100.0;
  static const double coWarningThreshold = 35.0;
  static const double coAlarmThreshold = 50.0;
  static const int aiAlarmMinClass = 3; // Class 3 (HIGH DANGER) & 4 (CRITICAL)
}
