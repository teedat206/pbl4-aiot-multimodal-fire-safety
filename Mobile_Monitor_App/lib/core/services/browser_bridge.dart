// Conditional Import an toàn: trên Web dùng `browser_bridge_web.dart` (package:web),
// trên Dart VM (flutter test) / mobile / desktop dùng `browser_bridge_stub.dart`.
export 'browser_platform.dart';
export 'browser_bridge_stub.dart'
    if (dart.library.js_interop) 'browser_bridge_web.dart';
