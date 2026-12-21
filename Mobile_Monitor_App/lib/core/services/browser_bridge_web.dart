import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'browser_platform.dart';

/// Hàm JS định nghĩa trong `web/index.html` (CSS View Transitions + `clip-path: circle`).
@JS('pbl4SupportsThemeTransition')
external JSBoolean _jsSupportsThemeTransition();

@JS('pbl4ThemeTransition')
external JSPromise<JSBoolean> _jsThemeTransition(
  JSNumber x,
  JSNumber y,
  JSNumber durationMs,
  JSString easing,
  JSFunction apply,
);

/// Triển khai thật trên trình duyệt bằng `package:web` + `dart:js_interop`
/// (tương thích dart2js & Wasm). Mọi lời gọi đều bọc try/catch để không làm sập app.
class BrowserAlertBridge implements BrowserPlatform {
  @override
  bool get supportsNotifications {
    try {
      web.Notification.permission;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  String get notificationPermission {
    try {
      return web.Notification.permission;
    } catch (_) {
      return 'unsupported';
    }
  }

  @override
  Future<String> requestNotificationPermission() async {
    try {
      final result = await web.Notification.requestPermission().toDart;
      return result.toDart;
    } catch (_) {
      return notificationPermission;
    }
  }

  @override
  void showNotification(String title, String body, {String? tag}) {
    try {
      if (web.Notification.permission != 'granted') return;
      web.Notification(
        title,
        web.NotificationOptions(
          body: body,
          tag: tag ?? 'pbl4-fire-alert',
        ),
      );
    } catch (_) {
      // Bỏ qua nếu trình duyệt chặn / không hỗ trợ
    }
  }

  @override
  void setDocumentTitle(String title) {
    try {
      web.document.title = title;
    } catch (_) {}
  }

  @override
  Future<bool> requestFullscreen() async {
    try {
      final el = web.document.documentElement;
      if (el == null) return false;
      await el.requestFullscreen().toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> exitFullscreen() async {
    try {
      if (web.document.fullscreenElement != null) {
        await web.document.exitFullscreen().toDart;
      }
    } catch (_) {}
  }

  @override
  bool get isFullscreen {
    try {
      return web.document.fullscreenElement != null;
    } catch (_) {
      return false;
    }
  }

  @override
  void Function() onFullscreenChange(
    void Function(bool isFullscreen) callback,
  ) {
    final JSFunction handler = ((web.Event _) {
      callback(isFullscreen);
    }).toJS;
    try {
      web.document.addEventListener('fullscreenchange', handler);
    } catch (_) {}
    return () {
      try {
        web.document.removeEventListener('fullscreenchange', handler);
      } catch (_) {}
    };
  }

  @override
  void openUrl(String url, {bool download = false, String? fileName}) {
    try {
      final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
      anchor.href = url;
      anchor.target = '_blank';
      anchor.rel = 'noopener';
      if (download) {
        anchor.download = fileName ?? '';
      }
      anchor.click();
    } catch (_) {}
  }

  @override
  bool get supportsViewTransitions {
    try {
      return _jsSupportsThemeTransition().toDart;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> runThemeViewTransition({
    required double x,
    required double y,
    required Future<void> Function() applyTheme,
    int durationMs = 500,
    String easing = 'cubic-bezier(0.65, 0, 0.35, 1)',
  }) async {
    var applied = false;
    Future<void> wrapped() async {
      applied = true;
      await applyTheme();
    }

    try {
      final JSFunction callback = (() => wrapped().toJS).toJS;
      await _jsThemeTransition(
        x.toJS,
        y.toJS,
        durationMs.toJS,
        easing.toJS,
        callback,
      ).toDart;
    } catch (_) {
      // Transition lỗi giữa chừng: nếu theme đã đổi thì coi như xong, ngược lại để caller fallback
    }
    return applied;
  }
}
