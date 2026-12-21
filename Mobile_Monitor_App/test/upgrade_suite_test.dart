import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/data/models/telemetry_model.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/services/alert_log_processor.dart';
import 'package:pbl4_app/services/freshness_and_escalation.dart';

void main() {
  group('DataFreshnessCalculator (D1)', () {
    final t0 = DateTime(2026, 12, 21, 9, 0, 0);

    test('formats waiting, fresh (<12s), stale (>=12s), and resets smoothly',
        () {
      final empty = DataFreshnessCalculator.evaluate(
        hasData: false,
        lastReceivedAt: null,
        now: t0,
      );
      expect(empty.isStale, false);
      expect(empty.label, 'Chưa có dữ liệu');

      final fresh0 = DataFreshnessCalculator.evaluate(
        hasData: true,
        lastReceivedAt: t0,
        now: t0,
      );
      expect(fresh0.ageSeconds, 0);
      expect(fresh0.isStale, false);
      expect(fresh0.label, 'Cập nhật 0s trước');

      final fresh9 = DataFreshnessCalculator.evaluate(
        hasData: true,
        lastReceivedAt: t0,
        now: t0.add(const Duration(seconds: 9)),
      );
      expect(fresh9.ageSeconds, 9);
      expect(fresh9.isStale, false);
      expect(fresh9.label, 'Cập nhật 9s trước');

      final stale15 = DataFreshnessCalculator.evaluate(
        hasData: true,
        lastReceivedAt: t0,
        now: t0.add(const Duration(seconds: 15)),
      );
      expect(stale15.ageSeconds, 15);
      expect(stale15.isStale, true);
      expect(stale15.label, 'Dữ liệu cũ 15s trước');
    });
  });

  group('EscalationDetector (B1)', () {
    final t0 = DateTime(2026, 12, 21, 9, 5, 0);

    test('triggers only on upward transitions to T3/T4 without repeating', () {
      final det = EscalationDetector();

      expect(det.evaluate(hasData: true, level: 0, at: t0), isNull);
      expect(det.evaluate(hasData: true, level: 1, at: t0), isNull);
      expect(det.evaluate(hasData: true, level: 2, at: t0), isNull);

      // T2 -> T3 triggers
      final e1 = det.evaluate(hasData: true, level: 3, at: t0);
      expect(e1, isNotNull);
      expect(e1!.toastMessage, 'Leo thang T2 → T3');

      // Staying at T3 must NOT re-trigger
      expect(det.evaluate(hasData: true, level: 3, at: t0), isNull);
      expect(det.evaluate(hasData: true, level: 3, at: t0), isNull);

      // T3 -> T4 triggers
      final e2 = det.evaluate(hasData: true, level: 4, at: t0);
      expect(e2, isNotNull);
      expect(e2!.toastMessage, 'Leo thang T3 → T4');

      // Staying at T4 or dropping T4 -> T3 must NOT trigger
      expect(det.evaluate(hasData: true, level: 4, at: t0), isNull);
      expect(det.evaluate(hasData: true, level: 3, at: t0), isNull);

      // Dropping to T0 then rising to T4 triggers cleanly again
      expect(det.evaluate(hasData: true, level: 0, at: t0), isNull);
      final e3 = det.evaluate(hasData: true, level: 4, at: t0);
      expect(e3, isNotNull);
      expect(e3!.toastMessage, 'Leo thang T0 → T4');
    });
  });

  group('AlertLogProcessor (A4 Filter & B5 Pin/Group)', () {
    final now = DateTime(2026, 12, 21, 9, 30, 50);

    final sampleEvents = [
      DashboardEventItem(
        id: 'e1',
        timestamp: DateTime(2026, 12, 21, 9, 30, 45),
        title: 'Nhiệt độ vượt mốc 40 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
      ),
      DashboardEventItem(
        id: 'e2',
        timestamp: DateTime(2026, 12, 21, 9, 30, 32),
        title: 'Nhiệt độ vượt mốc 40 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
      ),
      DashboardEventItem(
        id: 'e3',
        timestamp: DateTime(2026, 12, 21, 9, 30, 12),
        title: 'Nhiệt độ vượt mốc 40 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
      ),
      DashboardEventItem(
        id: 'e4',
        timestamp: DateTime(2026, 12, 21, 9, 29, 55),
        title: 'Nhiệt độ vượt mốc 40 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
      ),
      DashboardEventItem(
        id: 'e5',
        timestamp: DateTime(2026, 12, 21, 9, 20, 10),
        title: 'Phát hiện lửa (88%)',
        source: 'AI Vision',
        level: 4,
      ),
    ];

    test('filters accurately by level, source, time range, and search keyword',
        () {
      final onlyT4 = AlertLogProcessor.filterEvents(
        events: sampleEvents,
        levelFilter: 4,
        now: now,
      );
      expect(onlyT4.map((e) => e.id), ['e5']);

      final onlyAi = AlertLogProcessor.filterEvents(
        events: sampleEvents,
        sourceFilter: AlertSourceFilter.aiVision,
        now: now,
      );
      expect(onlyAi.map((e) => e.id), ['e5']);

      final onlySensor = AlertLogProcessor.filterEvents(
        events: sampleEvents,
        sourceFilter: AlertSourceFilter.sensor,
        now: now,
      );
      expect(onlySensor.length, 4);

      final last5m = AlertLogProcessor.filterEvents(
        events: sampleEvents,
        timeRangeFilter: AlertTimeRangeFilter.last5m,
        now: now,
      );
      expect(last5m.length, 4);

      final byKeyword = AlertLogProcessor.filterEvents(
        events: sampleEvents,
        query: 'lửa',
        now: now,
      );
      expect(byKeyword.map((e) => e.id), ['e5']);
    });

    test('groups consecutive matching events within the same minute and keeps pinned on top',
        () {
      final groups = AlertLogProcessor.buildGroupedLogs(
        pinnedFiltered: [sampleEvents[4]], // e5 pinned
        regularFiltered: sampleEvents,
      );

      // 1 pinned (e5) + 1 group of 3 (e1,e2,e3 in 09:30) + 1 single (e4 in 09:29)
      expect(groups.length, 3);
      expect(groups[0].isPinned, true);
      expect(groups[0].primary.id, 'e5');

      expect(groups[1].isPinned, false);
      expect(groups[1].count, 3);
      expect(groups[1].items.map((e) => e.id), ['e1', 'e2', 'e3']);

      expect(groups[2].count, 1);
      expect(groups[2].primary.id, 'e4');
    });
  });

  group('DashboardController Pin Survival & Escalation Integration', () {
    setUp(() {
      Get.testMode = true;
      AppSettingsStorage.clearForTest();
    });

    tearDown(() => Get.reset());

    test('pinned event survives >50 new incoming events and live escalation triggers once',
        () {
      final ctrl = DashboardController();
      ctrl.onInit();
      ctrl.hasLiveSignal.value = true;

      final t0 = DateTime(2026, 12, 21, 9, 40, 0);
      ctrl.applyTelemetry(TelemetryModel(
        temp: 45.0,
        humidity: 50.0,
        gas: 1600.0,
        smoke: 100.0,
        co: 30.0,
        aiClass: 3,
        decision: 'Sự kiện quan trọng cần ghim',
        timestampUtc: t0,
      ));

      expect(ctrl.escalationTriggerCounter.value, 1);
      expect(ctrl.activeEscalationToast.value, 'Leo thang T0 → T3');

      final pinned = ctrl.eventLogs.first;
      ctrl.togglePinEvent(pinned);
      expect(ctrl.isEventPinned(pinned.id), true);

      // Push 55 distinct newer events at T3 -> pinned stays at top, no repeated escalation
      for (int i = 1; i <= 55; i++) {
        ctrl.applyTelemetry(TelemetryModel(
          temp: 45.0,
          humidity: 50.0,
          gas: 1600.0,
          smoke: 100.0,
          co: 30.0,
          aiClass: 3,
          decision: 'Log #$i',
          snapshotUrl: '/api/snapshots/s_$i.jpg',
          timestampUtc: t0.add(Duration(seconds: i)),
        ));
      }

      // Escalation counter stayed at 1 (no spam while staying at T3)
      expect(ctrl.escalationTriggerCounter.value, 1);

      // Pinned item is still first in filteredGroupedAlertLogs even after 55 newer events
      expect(ctrl.eventLogs.length, DashboardController.maxEventHistory);
      expect(ctrl.filteredGroupedAlertLogs.first.isPinned, true);
      expect(ctrl.filteredGroupedAlertLogs.first.primary.id, pinned.id);

      // Escalate T3 -> T4 -> counter increments to 2
      ctrl.applyTelemetry(TelemetryModel(
        temp: 58.0,
        humidity: 40.0,
        gas: 1800.0,
        smoke: 150.0,
        co: 60.0,
        aiClass: 4,
        decision: 'Báo động cháy',
        timestampUtc: t0.add(const Duration(seconds: 60)),
      ));
      expect(ctrl.escalationTriggerCounter.value, 2);
      expect(ctrl.activeEscalationToast.value, 'Leo thang T3 → T4');

      // Check D1 staleness detection
      ctrl.refreshDataFreshness(
        now: ctrl.lastPacketReceivedAt.value!.add(const Duration(seconds: 15)),
      );
      expect(ctrl.isDataStale.value, true);
      expect(ctrl.dataFreshnessLabel, 'Dữ liệu cũ 15s trước');

      ctrl.onClose();
    });
  });
}
