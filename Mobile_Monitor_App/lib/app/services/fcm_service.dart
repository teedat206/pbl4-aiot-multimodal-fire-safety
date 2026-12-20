import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:vibration/vibration.dart';

// BẮT BUỘC: Hàm này phải nằm ngoài Class (Top-level function)
// @pragma('vm:entry-point') giúp Dart giữ lại hàm này khi biên dịch Native Android
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('[FCM] Background Firebase init error: $e');
  }
  debugPrint('[FCM] Nhận cảnh báo ngầm từ hệ thống: ${message.messageId}');

  await FcmService.triggerAlarm();
}

class FcmService {
  static final AudioPlayer _audioPlayer = AudioPlayer();
  static final RxBool isAlarmPlaying = false.obs;
  static final RxBool soundEnabled = true.obs;
  static final RxDouble alarmVolume = 0.8.obs;
  static final RxBool audioBlockedOnWeb = false.obs;

  static Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    alarmVolume.value = clamped;
    try {
      await _audioPlayer.setVolume(clamped);
    } catch (e) {
      debugPrint('[Alarm] Lỗi cập nhật âm lượng: $e');
    }
  }

  /// Phát thử còi báo động ngắn (1.6 giây) dùng trong mục Cài đặt
  static Future<void> previewAlarm() async {
    if (!soundEnabled.value) return;
    try {
      await _audioPlayer.stop();
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      await _audioPlayer.setVolume(alarmVolume.value.clamp(0.0, 1.0));
      await _audioPlayer.play(AssetSource('sounds/alarm.wav'));
      audioBlockedOnWeb.value = false;
      Future<void>.delayed(const Duration(milliseconds: 1600), () async {
        if (!isAlarmPlaying.value) {
          try {
            await _audioPlayer.stop();
          } catch (_) {}
        }
      });
    } catch (e) {
      debugPrint('[Alarm] Lỗi phát thử còi báo động: $e');
      if (kIsWeb) {
        audioBlockedOnWeb.value = true;
      }
    }
  }

  static Future<void> init() async {
    // Trên trình duyệt Web chưa cấu hình Firebase Web Push → bỏ qua FCM native
    if (kIsWeb) {
      debugPrint('[FCM] Web mode: bỏ qua FirebaseMessaging native init.');
      return;
    }

    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // Yêu cầu quyền hiển thị thông báo (bắt buộc trên Android 13+ và iOS)
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // 1. Lắng nghe thông báo khi app đang bị đóng hoặc chạy ngầm (Background/Terminated)
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // 2. Lắng nghe thông báo khi app đang mở trên màn hình (Foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('[FCM] Nhận cảnh báo khi đang mở app: ${message.messageId}');
      triggerAlarm();
    });
  }

  /// Kích hoạt phần cứng thiết bị (Loa & Cục rung nếu chạy trên Mobile)
  static Future<void> triggerAlarm() async {
    if (isAlarmPlaying.value) return;
    isAlarmPlaying.value = true;

    // 1. Kích hoạt chế độ rung (chỉ trên Mobile, bỏ qua trên Web)
    if (!kIsWeb) {
      try {
        final hasVibrator = await Vibration.hasVibrator();
        if (hasVibrator == true) {
          Vibration.vibrate(pattern: [0, 1000, 500, 1000, 500, 1000]);
        }
      } catch (e) {
        debugPrint('[Alarm] Lỗi kích hoạt rung: $e');
      }
    }

    // 2. Kích hoạt còi báo động (AudioPlayers hỗ trợ cả Web & Mobile)
    if (!soundEnabled.value) {
      return;
    }
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.setVolume(alarmVolume.value.clamp(0.0, 1.0));
      await _audioPlayer.play(AssetSource('sounds/alarm.wav'));
      audioBlockedOnWeb.value = false;
    } catch (e) {
      debugPrint('[Alarm] Lỗi phát âm thanh báo động: $e');
      if (kIsWeb) {
        // Trình duyệt Chrome/Edge chặn Autoplay khi người dùng chưa click vào trang
        audioBlockedOnWeb.value = true;
      }
    }
  }

  /// Tắt còi và dừng rung
  static Future<void> stopAlarm() async {
    isAlarmPlaying.value = false;
    audioBlockedOnWeb.value = false;
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('[Alarm] Lỗi dừng âm thanh: $e');
    }
    if (!kIsWeb) {
      try {
        await Vibration.cancel();
      } catch (e) {
        debugPrint('[Alarm] Lỗi dừng rung: $e');
      }
    }
  }
}
