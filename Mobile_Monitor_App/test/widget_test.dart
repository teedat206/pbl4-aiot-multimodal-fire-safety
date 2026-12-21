import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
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
      'Feathered CircularThemeReveal (550ms ShaderMask) animates from Topbar & Settings and respects Reduced Motion',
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

    expect(controller.isDarkMode.value, true);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.dark.pageBg,
    );

    // 1. Tap Topbar theme toggle button -> triggers 550ms Feathered ShaderMask reveal
    final toggleBtn = find.byIcon(Icons.light_mode_outlined);
    expect(toggleBtn, findsOneWidget);
    await tester.tap(toggleBtn);

    // Allow endOfFrame + toImage() to resolve on raster thread
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    // Underlying theme snaps instantaneously to Light Mode while ShaderMask feathered overlay animates
    expect(controller.isDarkMode.value, false);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.light.pageBg,
    );
    expect(find.byType(CircularThemeReveal), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CircularThemeReveal),
        matching: find.byType(ShaderMask),
      ),
      findsOneWidget,
    );

    // Mid-flight at 240ms: ShaderMask overlay still active; completes cleanly after 550ms
    await tester.pump(const Duration(milliseconds: 240));
    expect(
      find.descendant(
        of: find.byType(CircularThemeReveal),
        matching: find.byType(ShaderMask),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(CircularThemeReveal),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );

    // 2. Open Settings tab -> verify 550ms copy & tap 'Tối (Dark)' card -> triggers Feathered Reveal
    controller.selectTab(DashboardNavTab.settings);
    await tester.pumpAndSettle();
    expect(find.textContaining('550ms'), findsOneWidget);

    await tester.tap(find.text('Tối (Dark)'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(controller.isDarkMode.value, true);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppPalette.dark.pageBg,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // 3. Reduced Motion enabled -> instant switch with ZERO ShaderMask overlay
    controller.setReducedMotion(true);
    await tester.pump();
    await tester.tap(find.text('Sáng (Light)'));
    await tester.pump();
    expect(controller.isDarkMode.value, false);
    expect(
      find.descendant(
        of: find.byType(CircularThemeReveal),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );

    if (Get.isRegistered<SignalRService>()) {
      await Get.find<SignalRService>().stopConnection();
    }
    controller.onClose();
    Get.reset();
  });
}
