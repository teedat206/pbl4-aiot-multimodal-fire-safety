import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/data/models/alert_log_model.dart';
import 'package:pbl4_app/app/data/models/telemetry_model.dart';
import 'package:pbl4_app/core/constants/app_constants.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/modules/history/controllers/history_controller.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    AppSettingsStorage.clearForTest();
  });

  tearDown(() {
    Get.reset();
  });

  group('TelemetryModel', () {
    test('parses SignalR JSON payload accurately', () {
      final model = TelemetryModel.fromJson({
        'smoke': 0.85,
        'gas': 300,
        'co': 150,
        'temp': 38,
        'class': 2,
      });

      expect(model.smoke, 0.85);
      expect(model.gas, 300.0);
      expect(model.co, 150.0);
      expect(model.temp, 38.0);
      expect(model.aiClass, 2);
    });

    test('uses safe defaults for missing fields', () {
      final model = TelemetryModel.fromJson({});
      expect(model.smoke, 0.0);
      expect(model.gas, 0.0);
      expect(model.co, 0.0);
      expect(model.temp, 0.0);
      expect(model.aiClass, 0);
      expect(model.timestampUtc, isNull);
    });

    test('parses ISO-8601 (with/without Z) and Unix s/ms timestamps to local', () {
      final withZ = TelemetryModel.parseTimestamp('2026-12-18T06:04:24Z');
      final withoutZ =
          TelemetryModel.parseTimestamp('2026-12-18T06:04:24.000000');
      final unixSec = TelemetryModel.parseTimestamp(1797573864);
      final unixMs = TelemetryModel.parseTimestamp(1797573864000);
      final invalid = TelemetryModel.parseTimestamp('not-a-timestamp');
      final zero = TelemetryModel.parseTimestamp(0);

      expect(withZ, isNotNull);
      expect(withoutZ, isNotNull);
      expect(unixSec, isNotNull);
      expect(unixMs, isNotNull);
      expect(withZ!.isUtc, isFalse);
      expect(
        withoutZ!.millisecondsSinceEpoch,
        withZ.millisecondsSinceEpoch,
      );
      expect(
        unixMs!.millisecondsSinceEpoch,
        unixSec!.millisecondsSinceEpoch,
      );
      expect(invalid, isNull);
      expect(zero, isNull);

      final fromPayload = TelemetryModel.fromJson({
        'temp': 41.5,
        'gas': 120,
        'class': 1,
        'timestamp': '2026-12-18T06:04:24',
      });
      expect(fromPayload.timestampUtc, isNotNull);
      expect(
        fromPayload.timestampUtc!.millisecondsSinceEpoch,
        withZ.millisecondsSinceEpoch,
      );
    });

    test('parses Backend .NET SignalR ReceiveTelemetry schema & resolves snapshotUrl', () {
      AppConstants.customHost = 'https://demo-backend.trycloudflare.com';
      final model = TelemetryModel.fromJson({
        'deviceId': 'esp32-s3-001',
        'timestamp': '2026-12-18T14:30:05+07:00',
        'temperature': 42.7,
        'humidity': 59.0,
        'gasPpm': 118.0,
        'aiVisionStatus': 'Không phát hiện lửa',
        'statusLevel': 'T1',
        'decision': 'Nhiệt độ 42,7 °C vượt mốc 40 °C',
        'snapshotUrl': '/api/snapshots/snap_20261218_143005_T1.jpg',
      });

      expect(model.deviceId, 'esp32-s3-001');
      expect(model.temp, 42.7);
      expect(model.humidity, 59.0);
      expect(model.gas, 118.0);
      expect(model.aiClass, 1);
      expect(model.statusLevel, 'T1');
      expect(model.yoloClass, 0);
      expect(model.aiVisionStatus, 'Không phát hiện lửa');
      expect(model.decision, 'Nhiệt độ 42,7 °C vượt mốc 40 °C');
      expect(
        AppConstants.resolveSnapshotUrl(model.snapshotUrl),
        'https://demo-backend.trycloudflare.com/api/snapshots/snap_20261218_143005_T1.jpg',
      );
    });
  });

  group('DashboardController FIFO & Controls', () {
    test('enforces max 60 FIFO points across all 4 sensor series', () {
      final controller = DashboardController();
      controller.onInit();

      for (int i = 0; i < 80; i++) {
        controller.applyTelemetry(
          TelemetryModel(
            smoke: 20.0 + i,
            gas: 100.0 + i,
            co: 10.0 + i,
            temp: 30.0 + i,
            aiClass: i % 5,
          ),
        );
      }

      expect(controller.tempChartData.length, DashboardController.maxDataPoints);
      expect(controller.gasChartData.length, DashboardController.maxDataPoints);
      expect(controller.smokeChartData.length, DashboardController.maxDataPoints);
      expect(controller.coChartData.length, DashboardController.maxDataPoints);

      // Oldest points were dropped: the last pushed temp is 30 + 79 = 109
      expect(controller.tempChartData.last.y, 109.0);
      expect(controller.tempChartData.first.y, 50.0);

      controller.onClose();
    });

    test('toggles AI sensitivity mode and camera state', () {
      final controller = DashboardController();
      controller.onInit();

      expect(controller.selectedAiMode.value, AiSensitivityMode.standard);
      controller.setAiMode(AiSensitivityMode.cooking);
      expect(controller.selectedAiMode.value, AiSensitivityMode.cooking);

      expect(controller.isCameraRunning.value, true);
      controller.toggleCameraPower();
      expect(controller.isCameraRunning.value, false);
      controller.toggleOrRefreshCamera();
      expect(controller.isCameraRunning.value, true);

      controller.onClose();
    });

    test('starts in Live waiting mode by default and toggles Demo mode cleanly', () {
      final controller = DashboardController();
      controller.onInit();

      expect(controller.isMockMode.value, false);
      expect(controller.hasData, false);
      expect(controller.lastUpdatedText, '--:--:--');
      expect(controller.tempChartData, isEmpty);

      controller.setDemoMode(true);
      expect(controller.isMockMode.value, true);
      expect(controller.hasData, true);
      expect(controller.tempChartData.length, DashboardController.maxDataPoints);

      controller.setDemoMode(false);
      expect(controller.isMockMode.value, false);
      expect(controller.hasData, false);
      expect(controller.tempChartData, isEmpty);

      controller.onClose();
    });

    test('persists Backend URL & Demo mode across reload and supports ?api= query', () async {
      final controller = DashboardController();
      controller.onInit();

      await controller.updateServerHost(
        'https://guidelines-occurred-exactly-societies.trycloudflare.com///',
      );
      controller.setDemoMode(true);
      controller.onClose();

      // Simulate browser F5 reload (reset in-memory constants, then hydrate)
      AppConstants.customHost = null;
      AppConstants.initialDemoMode = false;
      await AppSettingsStorage.hydrateOnStartup();

      expect(
        AppConstants.apiBaseUrl,
        'https://guidelines-occurred-exactly-societies.trycloudflare.com',
      );
      expect(AppConstants.initialDemoMode, true);

      // Query param ?api=... takes priority and persists for subsequent reloads
      AppConstants.customHost = null;
      await AppSettingsStorage.hydrateOnStartup(
        currentUri: Uri.parse(
          'https://web-alpha-gilt-51.vercel.app/?api=https://new-tunnel.trycloudflare.com/#/',
        ),
      );
      expect(
        AppConstants.apiBaseUrl,
        'https://new-tunnel.trycloudflare.com',
      );
      expect(
        AppSettingsStorage.readSavedBackendUrl(),
        'https://new-tunnel.trycloudflare.com',
      );
    });

    test('syncs gasThresholdPpm/tempThresholdC and caps/dedups/sorts 50 snapshots', () {
      final controller = DashboardController();
      controller.onInit();

      expect(controller.gasThresholdPpm.value, 1500.0);
      expect(controller.tempThresholdC.value, 40.0);

      final baseTime = DateTime(2026, 12, 18, 17, 0, 0);
      // Push 55 distinct snapshots + 1 duplicate URL -> capped at 50, newest first
      for (int i = 0; i < 55; i++) {
        controller.applyTelemetry(
          TelemetryModel.fromJson({
            'deviceId': 'esp32-s3-001',
            'timestamp': baseTime.add(Duration(seconds: i)).toIso8601String(),
            'temperature': 41.0,
            'humidity': 55.0,
            'gasPpm': 320.0,
            'statusLevel': 'T1',
            'decision': 'Cảnh báo nhiệt #$i',
            'gasThresholdPpm': 1600,
            'tempThresholdC': 42,
            'snapshotUrl': '/api/snapshots/snap_$i.jpg',
          }),
        );
      }

      // Duplicate snapshot URL with newer timestamp should replace rather than duplicate
      controller.applyTelemetry(
        TelemetryModel.fromJson({
          'deviceId': 'esp32-s3-001',
          'timestamp': baseTime.add(const Duration(seconds: 99)).toIso8601String(),
          'temperature': 41.5,
          'humidity': 55.0,
          'gasPpm': 325.0,
          'statusLevel': 'T1',
          'decision': 'Cập nhật lại snap_54',
          'snapshotUrl': '/api/snapshots/snap_54.jpg',
        }),
      );

      expect(controller.gasThresholdPpm.value, 1600.0);
      expect(controller.tempThresholdC.value, 42.0);
      expect(controller.snapshotHistory.length, 50);
      expect(controller.eventLogs.length, 50);
      // Newest first
      expect(
        controller.snapshotHistory.first.timestamp
            .isAfter(controller.snapshotHistory[1].timestamp),
        true,
      );
      // No duplicate snap_54.jpg
      final dupCount = controller.snapshotHistory
          .where((s) => (s.snapshotUrl ?? '').endsWith('snap_54.jpg'))
          .length;
      expect(dupCount, 1);

      controller.onClose();
    });

    test('persists Dark/Light theme, Reduced Motion, and Alarm Volume', () async {
      final controller = DashboardController();
      controller.onInit();

      // Dark Mode is default
      expect(controller.isDarkMode.value, true);
      expect(controller.reducedMotion.value, false);

      controller.setDarkMode(false);
      controller.setReducedMotion(true);
      await controller.setAlarmVolume(0.45);
      controller.onClose();

      // Simulate reload
      AppConstants.initialDarkMode = true;
      AppConstants.initialReducedMotion = false;
      AppConstants.initialAlarmVolume = 0.8;
      await AppSettingsStorage.hydrateOnStartup();

      expect(AppConstants.initialDarkMode, false);
      expect(AppConstants.initialReducedMotion, true);
      expect(AppConstants.initialAlarmVolume, closeTo(0.45, 0.01));
    });
  });

  group('HistoryController Filters', () {
    test('filters logs by severity and date', () {
      final controller = HistoryController();
      controller.onInit();

      expect(controller.totalCount, 4);
      expect(controller.dangerCount, 2);
      expect(controller.warningCount, 1);

      controller.setSeverityFilter('DANGER');
      expect(controller.filteredLogs.length, 2);
      expect(controller.filteredLogs.every((l) => l.severity == 'DANGER'), true);

      controller.clearFilters();
      expect(controller.filteredLogs.length, 4);

      final today = DateTime.now();
      controller.setDateFilter(today);
      expect(
        controller.filteredLogs.every(
          (l) =>
              l.timestamp.year == today.year &&
              l.timestamp.month == today.month &&
              l.timestamp.day == today.day,
        ),
        true,
      );

      controller.onClose();
    });

    test('AlertLogModel.fromJson parses valid JSON', () {
      final log = AlertLogModel.fromJson({
        'id': '99',
        'timestamp': '2026-12-04T12:00:00Z',
        'alertType': 'Khí CO',
        'severity': 'DANGER',
        'value': '75 ppm',
        'message': 'Cảnh báo khí CO cao',
      });

      expect(log.id, '99');
      expect(log.alertType, 'Khí CO');
      expect(log.severity, 'DANGER');
      expect(log.value, '75 ppm');
    });
  });
}
