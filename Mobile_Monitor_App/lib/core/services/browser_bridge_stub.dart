import 'browser_platform.dart';

/// Bản stub cho Dart VM / Android / iOS / Desktop (không có trình duyệt) — mọi thao tác là no-op an toàn.
class BrowserAlertBridge implements BrowserPlatform {
  String lastTitle = '';

  @override
  bool get supportsNotifications => false;

  @override
  String get notificationPermission => 'unsupported';

  @override
  Future<String> requestNotificationPermission() async => 'unsupported';

  @override
  void showNotification(String title, String body, {String? tag}) {}

  @override
  void setDocumentTitle(String title) {
    lastTitle = title;
  }

  @override
  Future<bool> requestFullscreen() async => false;

  @override
  Future<void> exitFullscreen() async {}

  @override
  bool get isFullscreen => false;

  @override
  void Function() onFullscreenChange(
    void Function(bool isFullscreen) callback,
  ) {
    return () {};
  }

  @override
  void openUrl(String url, {bool download = false, String? fileName}) {}

  @override
  bool get supportsViewTransitions => false;

  @override
  Future<bool> runThemeViewTransition({
    required double x,
    required double y,
    required Future<void> Function() applyTheme,
    int durationMs = 500,
    String easing = 'cubic-bezier(0.65, 0, 0.35, 1)',
  }) async =>
      false;
}
