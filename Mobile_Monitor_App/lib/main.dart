import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get/get.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:pbl4_app/app/services/fcm_service.dart';
// 1. Bổ sung import SignalRService
import 'package:pbl4_app/app/services/signalr_service.dart'; 
import 'core/theme/app_theme.dart';
import 'routes/app_pages.dart';

// Cho phép kéo trượt (Scroll/Drag) bằng cả Chuột (Mouse) và Cảm ứng (Touch)
class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

void main() async {
  // 1. Đảm bảo Flutter Binding khởi tạo thành công
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Khởi tạo async có timeout để chống treo màn hình Splash
  if (!kIsWeb) {
    try {
      // Giới hạn thời gian chờ Firebase tối đa 4 giây
      await Firebase.initializeApp().timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          debugPrint('⚠️ Firebase init bị timeout (Bỏ qua để mở App)');
          return Firebase.app();
        },
      );

      // Giới hạn thời gian chờ FCM tối đa 3 giây
      await FcmService.init().timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          debugPrint('⚠️ FCM init bị timeout (Bỏ qua để mở App)');
        },
      );
    } catch (e) {
      debugPrint('⚠️ Lỗi khởi tạo dịch vụ: $e');
    }
  }

  // 3. Đăng ký SignalRService toàn cục & tự động kết nối Hub
  final signalRService = Get.put(SignalRService(), permanent: true);
  signalRService.startConnection();

  // 4. BẮT BUỘC: Gọi runApp để đưa giao diện lên màn hình
  runApp(
    GetMaterialApp(
      title: "AIoT Fire Safety",
      initialRoute: AppPages.INITIAL,
      getPages: AppPages.routes,
      theme: AppTheme.darkTheme,
      scrollBehavior: AppScrollBehavior(),
      debugShowCheckedModeBanner: false,
    ),
  );
}