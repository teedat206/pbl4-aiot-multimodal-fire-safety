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

  /// Trình duyệt có hỗ trợ CSS View Transitions API (`document.startViewTransition`) hay không.
  bool get supportsViewTransitions;

  /// Chạy hiệu ứng đổi chủ đề dạng vòng tròn sắc nét bằng CSS View Transitions:
  /// `::view-transition-new(root)` animate `clip-path: circle(0px at x y)` →
  /// `circle(endRadius at x y)` với `endRadius = hypot(max(x, W - x), max(y, H - y))`.
  ///
  /// [applyTheme] được gọi bên trong callback của `startViewTransition` và phải hoàn tất
  /// (kể cả đợi Flutter vẽ xong frame mới) trước khi trình duyệt chụp lớp "new".
  /// Trả về `true` nếu [applyTheme] đã được gọi (theme đã đổi); `false` nếu không thể chạy
  /// transition và [applyTheme] CHƯA được gọi (caller phải tự xử lý fallback).
  Future<bool> runThemeViewTransition({
    required double x,
    required double y,
    required Future<void> Function() applyTheme,
    int durationMs = 500,
    String easing = 'cubic-bezier(0.65, 0, 0.35, 1)',
  });
}
