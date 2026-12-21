import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
import 'package:pbl4_app/core/services/browser_platform.dart';
import 'package:pbl4_app/core/theme/app_theme.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/modules/dashboard/views/dashboard_view.dart';
import 'package:pbl4_app/modules/dashboard/widgets/combined_chart_and_logs_column.dart';
import 'package:pbl4_app/modules/dashboard/widgets/status_and_metrics_column.dart';
import 'package:pbl4_app/widgets/circular_theme_reveal.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });
  testWidgets(
      'DashboardView renders Sleek Dark Executive layout, Sidebar & Settings tabs',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.testMode = true;
    AppSettingsStorage.clearForTest();
    final controller = Get.put(DashboardController());
    controller.setReducedMotion(true);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const DashboardView(),
      ),
    );
    await tester.pump();

    expect(find.text('PBL4'), findsOneWidget);
    expect(find.text('FIRE SAFETY'), findsOneWidget);
    expect(find.text('Tổng quan'), findsOneWidget);
    expect(find.text('Lịch sử Snapshot'), findsWidgets);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('AI Vision'), findsWidgets);
    expect(find.text('Sơ đồ vùng giám sát'), findsNothing);
    expect(find.text('Nhật ký cảnh báo'), findsOneWidget);

    // Verify C4 minimalist Empty State actions when disconnected
    expect(find.text('Thử kết nối lại'), findsOneWidget);
    expect(find.text('Chạy chế độ Demo'), findsOneWidget);
    expect(find.text('Đổi URL Server'), findsOneWidget);

    // Verify AlertLogsPanel fills full right column height flush with left column
    final leftStatusTop =
        tester.getTopLeft(find.byType(StatusAndMetricsSection)).dy;
    final leftChartBottom =
        tester.getBottomLeft(find.byType(CombinedChartCard)).dy;
    final rightLogsRect = tester.getRect(find.byType(AlertLogsPanel));
    expect(rightLogsRect.top, closeTo(leftStatusTop, 0.5));
    expect(rightLogsRect.bottom, closeTo(leftChartBottom, 0.5));

    // Switch to Settings tab and verify all 4 groups + browser notification controls exist
    controller.selectTab(DashboardNavTab.settings);
    await tester.pumpAndSettle();
    expect(find.text('1. Kết nối & Nguồn dữ liệu'), findsOneWidget);
    expect(find.text('2. Giao diện & Hiệu ứng'), findsOneWidget);
    expect(find.text('3. Cảnh báo & Âm thanh'), findsOneWidget);
    expect(find.text('Thông báo trình duyệt (T3/T4)'), findsOneWidget);
    expect(find.text('4. Thiết bị & Hệ thống'), findsOneWidget);

    if (Get.isRegistered<SignalRService>()) {
      await Get.find<SignalRService>().stopConnection();
    }
    controller.onClose();
    Get.reset();
  });

  testWidgets(
      'Global shortcuts (F, Esc, M, D, Space, ?) work and are strictly suppressed inside TextField',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.testMode = true;
    AppSettingsStorage.clearForTest();
    final controller = Get.put(DashboardController());
    controller.setReducedMotion(true);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const DashboardView(),
      ),
    );
    await tester.pump();

    // 1. Test shortcuts on Overview (no TextField focused)
    expect(controller.isKioskMode.value, false);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    expect(controller.isKioskMode.value, true);
    expect(
      find.text('Chế độ trình chiếu · Nhấn F hoặc Esc để thoát'),
      findsOneWidget,
    );

    // Esc exits Kiosk Mode when no modal is open
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(controller.isKioskMode.value, false);

    // M toggles sound & shows compact toast
    final initialSound = controller.soundEnabled.value;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(controller.soundEnabled.value, !initialSound);

    // D toggles Dark <-> Light Mode
    final initialDark = controller.isDarkMode.value;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(controller.isDarkMode.value, !initialDark);

    // Space toggles Chart Pause / Live
    expect(controller.isChartPaused.value, false);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(controller.isChartPaused.value, true);

    // ? (Shift + /) opens Shortcuts Help modal
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.slash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('Phím tắt bàn phím'), findsOneWidget);

    // Close modal via Navigator
    Navigator.of(tester.element(find.text('Phím tắt bàn phím'))).pop();
    await tester.pumpAndSettle();

    // 2. Navigate to Settings and focus Backend URL TextField
    controller.selectTab(DashboardNavTab.settings);
    await tester.pumpAndSettle();

    final textFieldFinder = find.byType(TextField);
    expect(textFieldFinder, findsOneWidget);
    await tester.tap(textFieldFinder);
    await tester.pump();

    final kioskBefore = controller.isKioskMode.value;
    final soundBefore = controller.soundEnabled.value;
    final darkBefore = controller.isDarkMode.value;
    final pausedBefore = controller.isChartPaused.value;

    // Press F, M, D, Space, ? while focused in TextField -> NONE should trigger shortcuts
    for (final key in [
      LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.keyM,
      LogicalKeyboardKey.keyD,
      LogicalKeyboardKey.space,
    ]) {
      await tester.sendKeyDownEvent(key);
      await tester.sendKeyUpEvent(key);
      await tester.pump();
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.slash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();

    expect(controller.isKioskMode.value, kioskBefore);
    expect(controller.soundEnabled.value, soundBefore);
    expect(controller.isDarkMode.value, darkBefore);
    expect(controller.isChartPaused.value, pausedBefore);
    expect(find.text('Phím tắt bàn phím'), findsNothing);

    // Advance past shortcut toast timer & clean up
    await tester.pump(const Duration(seconds: 3));
    controller.onClose();
    Get.reset();
  });

  testWidgets(
      'Demo mode renders Rate-of-Rise, full-height AlertLogsPanel, Pause button & clickable Incident Evidence Modal without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.testMode = true;
    AppSettingsStorage.clearForTest();
    final controller = Get.put(DashboardController());
    controller.setReducedMotion(true);
    controller.setDemoMode(true);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const DashboardView(),
      ),
    );
    await tester.pump();

    // Verify Rate-of-Rise badge, Pause button & Incident Marker Rail render cleanly (no ZoneRadarCard)
    expect(find.text('Đang tăng nhanh'), findsOneWidget);
    expect(find.text('Sơ đồ vùng giám sát'), findsNothing);
    expect(find.text('Nhật ký cảnh báo'), findsOneWidget);
    expect(find.text('Tạm dừng'), findsOneWidget);
    expect(find.text('SỰ CỐ'), findsOneWidget);

    // Tap the T3 Incident Marker pill on the rail -> opens Incident Evidence Modal
    final t3Marker = find.descendant(
      of: find.byTooltip(
        '${DashboardController.formatHms(controller.visibleChartIncidents.last.timestamp)} · T3 · Nguy hiểm\nNhấn để soi bối cảnh & ảnh sự cố',
      ),
      matching: find.text('T3'),
    );
    expect(t3Marker, findsOneWidget);
    await tester.tap(t3Marker);
    await tester.pumpAndSettle();

    expect(find.text('Bối cảnh sự cố · T3 · Nguy hiểm'), findsOneWidget);
    Navigator.of(tester.element(find.text('Bối cảnh sự cố · T3 · Nguy hiểm')))
        .pop();
    await tester.pumpAndSettle();

    controller.setDemoMode(false);
    controller.onClose();
    Get.reset();
  });


  testWidgets(
      'Theme switch (non-View-Transitions fallback): 220ms fade overlay from Topbar & Settings, instant under Reduced Motion',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.testMode = true;
    AppSettingsStorage.clearForTest();
    final controller = Get.put(DashboardController());
    controller.setReducedMotion(false);
    controller.setDarkMode(true);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const DashboardView(),
      ),
    );
    await tester.pump();

    final overlay = find.byKey(CircularThemeReveal.fadeOverlayKey);
    expect(controller.isDarkMode.value, true);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.dark.pageBg,
    );
    expect(overlay, findsNothing);

    // 1. Topbar toggle -> theme applied immediately, 220ms fade overlay runs then disappears
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pump();
    expect(controller.isDarkMode.value, false);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.light.pageBg,
    );
    expect(overlay, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(overlay, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(overlay, findsNothing);

    // 2. Settings copy updated (500ms, no feathered/550ms wording) & card tap switches theme
    controller.selectTab(DashboardNavTab.settings);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Chuyển chủ đề sáng/tối dạng vòng tròn mượt (500ms) và tùy chỉnh mức độ chuyển động',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('550ms'), findsNothing);
    expect(find.textContaining('mép mờ'), findsNothing);

    await tester.tap(find.text('Tối (Dark)'));
    await tester.pump();
    expect(controller.isDarkMode.value, true);
    expect(overlay, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(overlay, findsNothing);

    // 3. Reduced Motion -> instant switch, no overlay at all
    controller.setReducedMotion(true);
    await tester.pump();
    await tester.tap(find.text('Sáng (Light)'));
    await tester.pump();
    expect(controller.isDarkMode.value, false);
    expect(overlay, findsNothing);

    if (Get.isRegistered<SignalRService>()) {
      await Get.find<SignalRService>().stopConnection();
    }
    controller.onClose();
    Get.reset();
  });

  testWidgets(
      'CircularThemeReveal uses CSS View Transitions clip-path circle (500ms, cubic-bezier(0.65,0,0.35,1)) from click origin',
      (WidgetTester tester) async {
    final fake = _FakeViewTransitionPlatform();
    final key = GlobalKey<CircularThemeRevealState>();

    await tester.pumpWidget(
      MaterialApp(
        home: CircularThemeReveal(
          key: key,
          platform: fake,
          child: const Scaffold(body: Text('content')),
        ),
      ),
    );

    var applied = 0;
    final future = key.currentState!.switchTheme(
      globalOrigin: const Offset(320, 140),
      reducedMotion: false,
      onApplyTheme: () => applied++,
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    await future;

    expect(fake.calls, 1);
    expect(fake.lastX, 320);
    expect(fake.lastY, 140);
    expect(fake.lastDurationMs, 500);
    expect(fake.lastEasing, 'cubic-bezier(0.65, 0, 0.35, 1)');
    expect(applied, 1);
    // View Transitions path: no Flutter-side overlay at all
    expect(find.byKey(CircularThemeReveal.fadeOverlayKey), findsNothing);

    // Reduced Motion -> never calls the browser transition
    final before = fake.calls;
    final f2 = key.currentState!.switchTheme(
      globalOrigin: const Offset(10, 10),
      reducedMotion: true,
      onApplyTheme: () => applied++,
    );
    await f2;
    expect(fake.calls, before);
    expect(applied, 2);
  });
}

class _FakeViewTransitionPlatform implements BrowserPlatform {
  int calls = 0;
  double? lastX;
  double? lastY;
  int? lastDurationMs;
  String? lastEasing;

  @override
  bool get supportsViewTransitions => true;

  @override
  Future<bool> runThemeViewTransition({
    required double x,
    required double y,
    required Future<void> Function() applyTheme,
    int durationMs = 500,
    String easing = 'cubic-bezier(0.65, 0, 0.35, 1)',
  }) async {
    calls++;
    lastX = x;
    lastY = y;
    lastDurationMs = durationMs;
    lastEasing = easing;
    await applyTheme();
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
