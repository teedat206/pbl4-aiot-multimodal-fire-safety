import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/data/models/telemetry_model.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
import 'package:pbl4_app/core/services/browser_alert_manager.dart';
import 'package:pbl4_app/core/services/browser_platform.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/services/rate_of_rise_calculator.dart';

class _FakeBrowserPlatform implements BrowserPlatform {
  @override
  bool supportsNotifications = true;

  @override
  String notificationPermission = 'granted';

  String lastTitle = '';
  final List<(String, String, String?)> notifications = [];
  bool fullscreen = false;
  void Function(bool)? _fsListener;

  @override
  Future<String> requestNotificationPermission() async =>
      notificationPermission;

  @override
  void showNotification(String title, String body, {String? tag}) {
    notifications.add((title, body, tag));
  }

  @override
  void setDocumentTitle(String title) {
    lastTitle = title;
  }

  @override
  Future<bool> requestFullscreen() async {
    fullscreen = true;
    return true;
  }

  @override
  Future<void> exitFullscreen() async {
    fullscreen = false;
  }

  @override
  bool get isFullscreen => fullscreen;

  @override
  void Function() onFullscreenChange(
      void Function(bool isFullscreen) callback) {
    _fsListener = callback;
    return () => _fsListener = null;
  }

  void simulateFullscreenExit() {
    fullscreen = false;
    _fsListener?.call(false);
  }

  @override
  void openUrl(String url, {bool download = false, String? fileName}) {}

  @override
  bool get supportsViewTransitions => false;

  @override
  Future<bool> runThemeViewTransition({
    required double x,
    required double y,
    required Future<void> Function() applyTheme,
    int durationMs = 500,
    String easing = 'cubic-bezier(0.65, 0, 0.35, 1)',
  }) async =>
      false;
}

void main() {
  group('RateOfRiseCalculator', () {
    final t0 = DateTime(2026, 12, 20, 14, 0, 0);

    test('returns insufficient with 0 or 1 sample', () {
      final calc = RateOfRiseCalculator();
      expect(calc.compute().hasEnoughData, false);
      expect(calc.compute().isRapidRise, false);

      calc.addSample(t0, 30.0, 100.0);
      final res = calc.compute();
      expect(res.hasEnoughData, false);
      expect(res.tempRatePer10s, isNull);
      expect(res.gasRatePerSec, isNull);
      expect(res.isRapidRise, false);
    });

    test('returns insufficient when sample span is < 2 seconds', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 30.0, 100.0);
      calc.addSample(t0.add(const Duration(milliseconds: 1500)), 35.0, 500.0);

      final res = calc.compute();
      expect(res.hasEnoughData, false);
      expect(res.isRapidRise, false);
    });

    test('detects slow rise without triggering isRapidRise', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 30.0, 100.0);
      calc.addSample(t0.add(const Duration(seconds: 10)), 31.0, 200.0);

      final res = calc.compute();
      expect(res.hasEnoughData, true);
      expect(res.tempRatePer10s, closeTo(1.0, 0.01)); // < 1.5 °C/10s
      expect(res.gasRatePerSec, closeTo(10.0, 0.01)); // < 50 ppm/s
      expect(res.isTempRapid, false);
      expect(res.isGasRapid, false);
      expect(res.isRapidRise, false);
      expect(RateOfRiseCalculator.formatTempRate(res.tempRatePer10s),
          '▲ +1.0 °C/10s');
      expect(RateOfRiseCalculator.formatGasRate(res.gasRatePerSec),
          '▲ +10 ppm/s');
    });

    test('detects rapid temperature rise (>= 1.5 °C/10s) even below 40 °C', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 32.0, 110.0);
      calc.addSample(t0.add(const Duration(seconds: 5)), 33.0, 115.0); // +2.0 °C/10s

      final res = calc.compute();
      expect(res.hasEnoughData, true);
      expect(res.tempRatePer10s, closeTo(2.0, 0.01));
      expect(res.isTempRapid, true);
      expect(res.isGasRapid, false);
      expect(res.isRapidRise, true);
      expect(RateOfRiseCalculator.formatTempRate(res.tempRatePer10s),
          '▲ +2.0 °C/10s');
    });

    test('detects rapid gas rise (>= 50 ppm/s) even below 1500 ppm', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 31.0, 200.0);
      calc.addSample(t0.add(const Duration(seconds: 4)), 31.1, 480.0); // +70 ppm/s

      final res = calc.compute();
      expect(res.hasEnoughData, true);
      expect(res.gasRatePerSec, closeTo(70.0, 0.01));
      expect(res.isTempRapid, false);
      expect(res.isGasRapid, true);
      expect(res.isRapidRise, true);
      expect(RateOfRiseCalculator.formatGasRate(res.gasRatePerSec),
          '▲ +70 ppm/s');
    });

    test('formats falling and stable values accurately', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 38.0, 400.0);
      calc.addSample(t0.add(const Duration(seconds: 10)), 37.9, 250.0);

      final res = calc.compute();
      expect(res.isRapidRise, false);
      expect(RateOfRiseCalculator.formatTempRate(res.tempRatePer10s),
          '— Ổn định');
      expect(RateOfRiseCalculator.formatGasRate(res.gasRatePerSec),
          '▼ -15 ppm/s');
      expect(RateOfRiseCalculator.directionOfTemp(res.tempRatePer10s), 0);
      expect(RateOfRiseCalculator.directionOfGas(res.gasRatePerSec), -1);
    });

    test('ignores out-of-order timestamps and clears cleanly on reset', () {
      final calc = RateOfRiseCalculator();
      calc.addSample(t0, 30.0, 100.0);
      calc.addSample(t0.add(const Duration(seconds: 5)), 32.0, 400.0);
      // Duplicate or older timestamp must be ignored
      calc.addSample(t0.add(const Duration(seconds: 5)), 99.0, 9999.0);
      calc.addSample(t0.add(const Duration(seconds: 3)), 99.0, 9999.0);

      expect(calc.sampleCount, 2);
      expect(calc.compute().tempRatePer10s, closeTo(4.0, 0.01));

      calc.reset();
      expect(calc.sampleCount, 0);
      expect(calc.compute().hasEnoughData, false);
      expect(calc.compute().isRapidRise, false);
    });
  });

  group('BrowserAlertManager', () {
    test('updates tab title for T0-T4, fires notification only on T3/T4 escalation with 15s cooldown', () {
      DateTime fakeNow = DateTime(2026, 12, 20, 14, 10, 0);
      final platform = _FakeBrowserPlatform();
      final mgr = BrowserAlertManager(platform, clock: () => fakeNow);

      // T0 -> default title
      mgr.update(
        hasData: true,
        level: 0,
        temp: 30,
        gas: 100,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, BrowserAlertManager.defaultTitle);
      expect(platform.notifications, isEmpty);

      // T1 -> dynamic title, no notification
      mgr.update(
        hasData: true,
        level: 1,
        temp: 41.2,
        gas: 120,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, '[T1] 41.2°C · PBL4 Monitor');
      expect(platform.notifications, isEmpty);

      // T2 -> dynamic title, no notification
      mgr.update(
        hasData: true,
        level: 2,
        temp: 39.0,
        gas: 1120,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, '[T2] 1120 ppm · PBL4 Monitor');
      expect(platform.notifications, isEmpty);

      // Escalation T2 -> T3 -> fires notification once & starts flip timer
      mgr.update(
        hasData: true,
        level: 3,
        temp: 43.0,
        gas: 1350,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, contains('T3 NGUY HIỂM'));
      expect(platform.notifications.length, 1);
      expect(mgr.isFlipping, true);

      // Stay at T3 -> no duplicate notification
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      mgr.update(
        hasData: true,
        level: 3,
        temp: 43.5,
        gas: 1360,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.notifications.length, 1);

      // Drop to T2 then re-escalate to T3 within 15s cooldown -> suppressed
      fakeNow = fakeNow.add(const Duration(seconds: 3));
      mgr.update(
        hasData: true,
        level: 2,
        temp: 39.0,
        gas: 1100,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      fakeNow = fakeNow.add(const Duration(seconds: 3));
      mgr.update(
        hasData: true,
        level: 3,
        temp: 44.0,
        gas: 1400,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.notifications.length, 1);

      // Escalation T3 -> T4 (new tier) -> fires immediately
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      mgr.update(
        hasData: true,
        level: 4,
        temp: 48.0,
        gas: 1620,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, contains('T4 BÁO CHÁY'));
      expect(platform.notifications.length, 2);

      // Return to T0 -> restores default title and stops flip timer
      mgr.update(
        hasData: true,
        level: 0,
        temp: 31.0,
        gas: 120,
        notificationsEnabled: true,
        eventTime: fakeNow,
      );
      expect(platform.lastTitle, BrowserAlertManager.defaultTitle);
      expect(mgr.isFlipping, false);

      mgr.dispose();
    });
  });

  group('DashboardController Chart Pause & Incident Markers', () {
    setUp(() {
      Get.testMode = true;
      AppSettingsStorage.clearForTest();
    });

    tearDown(() => Get.reset());

    test('buffers live telemetry silently while chart is paused and snaps to live on resume', () {
      final platform = _FakeBrowserPlatform();
      final ctrl = DashboardController(browserPlatform: platform);
      ctrl.onInit();

      final t0 = DateTime(2026, 12, 20, 15, 0, 0);
      for (int i = 0; i < 5; i++) {
        ctrl.applyTelemetry(TelemetryModel(
          deviceId: 'esp32-s3-001',
          temp: 35.0 + i,
          humidity: 55.0,
          gas: 200.0 + i * 20,
          smoke: 50.0,
          co: 10.0,
          aiClass: i == 3 ? 2 : 0,
          timestampUtc: t0.add(Duration(seconds: i)),
        ));
      }

      expect(ctrl.displayedTempChartData.length, 5);
      expect(ctrl.incidents.length, 1);
      expect(ctrl.visibleChartIncidents.length, 1);

      // Pause chart
      ctrl.toggleChartPause();
      expect(ctrl.isChartPaused.value, true);

      // Push 3 more live telemetry samples while paused
      for (int i = 5; i < 8; i++) {
        ctrl.applyTelemetry(TelemetryModel(
          deviceId: 'esp32-s3-001',
          temp: 45.0 + i,
          humidity: 50.0,
          gas: 1600.0,
          smoke: 120.0,
          co: 40.0,
          aiClass: 3,
          timestampUtc: t0.add(Duration(seconds: i)),
        ));
      }

      // Displayed chart remains frozen at 5 points while background buffer has 8
      expect(ctrl.displayedTempChartData.length, 5);
      expect(ctrl.tempChartData.length, 8);

      // Resume -> snaps smoothly to live 8 points + new incident
      ctrl.toggleChartPause();
      expect(ctrl.isChartPaused.value, false);
      expect(ctrl.displayedTempChartData.length, 8);
      expect(ctrl.incidents.length, 2);

      ctrl.onClose();
    });
  });
}
