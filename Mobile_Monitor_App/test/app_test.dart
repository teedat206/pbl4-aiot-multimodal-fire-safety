import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/data/models/alert_log_model.dart';
import 'package:pbl4_app/app/data/models/telemetry_model.dart';
import 'package:pbl4_app/core/constants/app_constants.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/modules/history/controllers/history_controller.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    AppConstants.customHost = null;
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
