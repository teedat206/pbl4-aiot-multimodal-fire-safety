import 'package:get/get.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import '../controllers/dashboard_controller.dart';

class DashboardBinding extends Bindings {
  @override
  void dependencies() {
    if (!Get.isRegistered<SignalRService>()) {
      final signalRService = Get.put(SignalRService(), permanent: true);
      signalRService.startConnection();
    }

    Get.lazyPut<DashboardController>(
      () => DashboardController(),
    );
  }
}
