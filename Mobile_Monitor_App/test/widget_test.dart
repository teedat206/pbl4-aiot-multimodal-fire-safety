import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import 'package:pbl4_app/modules/dashboard/controllers/dashboard_controller.dart';
import 'package:pbl4_app/modules/dashboard/views/dashboard_view.dart';

void main() {
  testWidgets('DashboardView renders Control Room header & AI Vision card in Live waiting mode',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.testMode = true;
    final controller = Get.put(DashboardController());

    await tester.pumpWidget(const GetMaterialApp(home: DashboardView()));
    await tester.pump();

    expect(find.text('PBL4 Fire Safety Monitor'), findsOneWidget);
    expect(find.text('AI Vision'), findsOneWidget);
    expect(find.text('Đang chờ tín hiệu từ Backend'), findsOneWidget);

    if (Get.isRegistered<SignalRService>()) {
      await Get.find<SignalRService>().stopConnection();
    }
    controller.onClose();
    Get.reset();
  });
}
