/// Giao diện nền tảng trình duyệt (không phụ thuộc `dart:html` / `package:web`)
/// để logic cảnh báo ngoài tab có thể chạy và unit test trên Dart VM.
abstract class BrowserPlatform {
  /// Trình duyệt có hỗ trợ Web Notification API hay không.
  bool get supportsNotifications;

  /// `granted` | `denied` | `default` | `unsupported`
  String get notificationPermission;

  /// Xin quyền thông báo — CHỈ gọi trực tiếp trong user gesture (click/switch).
  Future<String> requestNotificationPermission();

  void showNotification(String title, String body, {String? tag});

  /// Đặt `document.title`.
  void setDocumentTitle(String title);

  /// Fullscreen API (best-effort, trả `false` nếu bị trình duyệt từ chối).
  Future<bool> requestFullscreen();
  Future<void> exitFullscreen();
  bool get isFullscreen;

  /// Lắng nghe `fullscreenchange`; trả về hàm hủy đăng ký.
  void Function() onFullscreenChange(void Function(bool isFullscreen) callback);

  /// Mở URL (tab mới) hoặc tải xuống nếu [download] = true.
  void openUrl(String url, {bool download = false, String? fileName});
}
