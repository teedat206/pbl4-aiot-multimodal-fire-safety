import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pbl4_app/app/services/fcm_service.dart';
import 'package:pbl4_app/app/services/signalr_service.dart';
import 'core/constants/app_constants.dart';
import 'core/services/app_settings_storage.dart';
import 'core/theme/app_theme.dart';
import 'routes/app_pages.dart';

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Nạp xong URL Backend (?api=... hoặc localStorage), Dark/Light, Demo, Volume TRƯỚC khi kết nối SignalR
  await AppSettingsStorage.hydrateOnStartup();
  FcmService.alarmVolume.value = AppConstants.initialAlarmVolume;

  if (!kIsWeb) {
    try {
      await Firebase.initializeApp().timeout(
        const Duration(seconds: 4),
        onTimeout: () => Firebase.app(),
      );
      await FcmService.init().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('Service init skipped: $e');
    }
  }

  final signalRService = Get.put(SignalRService(), permanent: true);
  signalRService.startConnection();

  runApp(const Pbl4MonitorApp());
}

class Pbl4MonitorApp extends StatelessWidget {
  const Pbl4MonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'PBL4 Fire Safety Monitor',
      initialRoute: AppPages.INITIAL,
      getPages: AppPages.routes,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode:
          AppConstants.initialDarkMode ? ThemeMode.dark : ThemeMode.light,
      scrollBehavior: AppScrollBehavior(),
      debugShowCheckedModeBanner: false,
    );
  }
}
