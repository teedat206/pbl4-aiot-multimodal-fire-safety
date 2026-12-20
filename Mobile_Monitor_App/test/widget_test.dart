import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import 'package:pbl4_app/core/services/app_settings_storage.dart';
import 'package:pbl4_app/core/theme/app_theme.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/modules/dashboard/views/dashboard_view.dart';

void main() {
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
    expect(find.text('AI Vision'), findsOneWidget);
    expect(find.text('Nhật ký cảnh báo'), findsOneWidget);

    // Switch to Settings tab and verify all 4 groups exist
    controller.selectTab(DashboardNavTab.settings);
    await tester.pumpAndSettle();
    expect(find.text('1. Kết nối & Nguồn dữ liệu'), findsOneWidget);
    expect(find.text('2. Giao diện & Hiệu ứng'), findsOneWidget);
    expect(find.text('3. Cảnh báo & Âm thanh'), findsOneWidget);
    expect(find.text('4. Thiết bị & Hệ thống'), findsOneWidget);

    if (Get.isRegistered<SignalRService>()) {
      await Get.find<SignalRService>().stopConnection();
    }
    controller.onClose();
    Get.reset();
  });
}
