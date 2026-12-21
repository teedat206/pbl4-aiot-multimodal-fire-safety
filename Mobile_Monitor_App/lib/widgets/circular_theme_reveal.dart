import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/services/browser_bridge.dart';

/// Hiệu ứng đổi Light Mode ↔ Dark Mode dạng vòng tròn SẮC NÉT (không mép mờ):
///
/// - **Web (Chrome/Edge/Safari 18+):** CSS View Transitions API (`document.startViewTransition`)
///   — `::view-transition-new(root)` animate `clip-path: circle(0px at x y)` →
///   `circle(endRadius at x y)` trên GPU trình duyệt, `500ms`, `cubic-bezier(0.65, 0, 0.35, 1)`,
///   `endRadius = hypot(max(x, W - x), max(y, H - y))`. Cấu hình CSS nằm trong `web/index.html`.
///   Không chụp ảnh khung hình, không mặt nạ gradient, không blur, không `saveLayer`.
/// - **Fallback** (trình duyệt cũ / không phải web / test VM): fade nhẹ `220ms`
///   (`Curves.easeInOutCubic`) bằng lớp phủ màu nền cũ (alpha thuần, không `saveLayer`).
/// - **Reduced Motion** (`reducedMotion || MediaQuery.disableAnimationsOf(context)`): đổi tức thì.
class CircularThemeReveal extends StatefulWidget {
  static const Duration transitionDuration = Duration(milliseconds: 500);
  static const String cssEasing = 'cubic-bezier(0.65, 0, 0.35, 1)';
  static const Duration fallbackDuration = Duration(milliseconds: 220);
  static const Curve fallbackCurve = Curves.easeInOutCubic;
  static const Key fadeOverlayKey = ValueKey('theme-fade-overlay');

  final Widget child;

  /// Cho phép tiêm nền tảng giả khi unit test; mặc định dùng cầu nối trình duyệt thật.
  final BrowserPlatform? platform;

  const CircularThemeReveal({
    super.key,
    required this.child,
    this.platform,
  });

  static CircularThemeRevealState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<CircularThemeRevealState>();
  }

  @override
  State<CircularThemeReveal> createState() => CircularThemeRevealState();
}

class CircularThemeRevealState extends State<CircularThemeReveal>
    with SingleTickerProviderStateMixin {
  late final BrowserPlatform _platform =
      widget.platform ?? BrowserAlertBridge();
  late final AnimationController _fadeCtrl;
  Color? _fadeColor;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: CircularThemeReveal.fallbackDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _clearFade();
        }
      });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _clearFade() {
    if (_fadeColor == null) return;
    _fadeColor = null;
    if (mounted) setState(() {});
  }

  Future<void> _awaitRenderedFrames() async {
    for (var i = 0; i < 2; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
  }

  /// Đổi chủ đề. [globalOrigin] là tọa độ click (toàn cục) — tâm vòng tròn loang.
  Future<void> switchTheme({
    required Offset? globalOrigin,
    required bool reducedMotion,
    required VoidCallback onApplyTheme,
  }) async {
    var applied = false;
    void applyOnce() {
      if (applied) return;
      applied = true;
      onApplyTheme();
    }

    final effectiveReduced =
        reducedMotion || MediaQuery.disableAnimationsOf(context);
    if (effectiveReduced) {
      _fadeCtrl.stop();
      _clearFade();
      applyOnce();
      return;
    }
    // Đang chạy transition khác -> đổi tức thì, không chồng hiệu ứng
    if (_busy) {
      applyOnce();
      return;
    }
    _busy = true;

    try {
      if (_platform.supportsViewTransitions) {
        final size = MediaQuery.sizeOf(context);
        final origin = globalOrigin ?? Offset(size.width - 100, 28);
        final handled = await _platform.runThemeViewTransition(
          x: origin.dx,
          y: origin.dy,
          durationMs: CircularThemeReveal.transitionDuration.inMilliseconds,
          easing: CircularThemeReveal.cssEasing,
          applyTheme: () async {
            applyOnce();
            await _awaitRenderedFrames();
          },
        );
        if (handled) return;
      }

      if (!mounted) {
        applyOnce();
        return;
      }
      // Fallback: fade nhẹ 220ms bằng lớp phủ màu nền cũ
      _fadeColor = Theme.of(context).scaffoldBackgroundColor;
      setState(() {});
      applyOnce();
      await _fadeCtrl.forward(from: 0.0).orCancel;
    } on TickerCanceled {
      // Bị hủy do dispose / đổi liên tiếp — bỏ qua
    } catch (e) {
      debugPrint('[ThemeReveal] fallback đổi tức thì: $e');
      applyOnce();
      _clearFade();
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fadeColor = _fadeColor;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (fadeColor != null)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                key: CircularThemeReveal.fadeOverlayKey,
                animation: _fadeCtrl,
                builder: (_, __) {
                  final t = CircularThemeReveal.fallbackCurve
                      .transform(_fadeCtrl.value);
                  return ColoredBox(
                    color: fadeColor.withValues(alpha: 0.92 * (1.0 - t)),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
