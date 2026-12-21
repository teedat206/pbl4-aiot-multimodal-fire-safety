import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Hiệu ứng chuyển Light Mode ↔ Dark Mode kiểu Circular Reveal (loang tròn 400ms từ vị trí nút bấm).
/// - Thuần Flutter (`RepaintBoundary` + `CustomClipper` evenOdd), 60fps trên Flutter Web, 0 xung đột dependency.
/// - Tôn trọng Reduced Motion (`reducedMotion || MediaQuery.disableAnimationsOf(context)`): chuyển tức thì.
/// - Tự fallback an toàn nếu môi trường test không hỗ trợ `toImage`.
class CircularThemeReveal extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const CircularThemeReveal({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 400),
  });

  static CircularThemeRevealState? maybeOf(BuildContext context) {
    return context.findAncestorStateOfType<CircularThemeRevealState>();
  }

  @override
  State<CircularThemeReveal> createState() => CircularThemeRevealState();
}

class CircularThemeRevealState extends State<CircularThemeReveal>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _animCtrl;
  ui.Image? _oldThemeSnapshot;
  Offset _origin = Offset.zero;
  double _pixelRatio = 1.0;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _clearSnapshot();
        }
      });
  }

  void _clearSnapshot() {
    _oldThemeSnapshot?.dispose();
    _oldThemeSnapshot = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _oldThemeSnapshot?.dispose();
    _oldThemeSnapshot = null;
    _animCtrl.dispose();
    super.dispose();
  }

  /// Kích hoạt chuyển chủ đề với hiệu ứng loang tròn từ [globalOrigin].
  /// Nếu [reducedMotion] = true hoặc hệ thống bật Reduced Motion thì chuyển ngay lập tức.
  Future<void> switchTheme({
    required Offset? globalOrigin,
    required bool reducedMotion,
    required VoidCallback onApplyTheme,
  }) async {
    final effectiveReduced =
        reducedMotion || MediaQuery.disableAnimationsOf(context);
    if (effectiveReduced) {
      _animCtrl.stop();
      _clearSnapshot();
      onApplyTheme();
      return;
    }

    try {
      final renderObj = _boundaryKey.currentContext?.findRenderObject();
      if (renderObj is! RenderRepaintBoundary || !renderObj.hasSize) {
        onApplyTheme();
        return;
      }

      final boxSize = renderObj.size;
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
      final localOrigin = globalOrigin != null
          ? renderObj.globalToLocal(globalOrigin)
          : Offset(boxSize.width - 100, 28);

      final image = await renderObj.toImage(pixelRatio: dpr);
      if (!mounted) {
        image.dispose();
        return;
      }

      _oldThemeSnapshot?.dispose();
      setState(() {
        _oldThemeSnapshot = image;
        _origin = localOrigin;
        _pixelRatio = dpr;
      });

      onApplyTheme();
      _animCtrl.forward(from: 0.0);
    } catch (_) {
      // Fallback an toàn trong Dart VM test hoặc trình duyệt không hỗ trợ snapshot
      _clearSnapshot();
      onApplyTheme();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (_oldThemeSnapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _animCtrl,
                  builder: (_, __) {
                    final t = Curves.easeInOutCubic.transform(_animCtrl.value);
                    return ClipPath(
                      clipper: _InvertedCircularRevealClipper(
                        center: _origin,
                        fraction: t,
                      ),
                      child: RawImage(
                        image: _oldThemeSnapshot,
                        scale: _pixelRatio,
                        fit: BoxFit.fill,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Cắt 1 lỗ tròn nở dần từ [center] trên lớp ảnh theme cũ để để lộ theme mới phía dưới.
class _InvertedCircularRevealClipper extends CustomClipper<Path> {
  final Offset center;
  final double fraction;

  const _InvertedCircularRevealClipper({
    required this.center,
    required this.fraction,
  });

  double _maxRadius(Size size) {
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  Path getClip(Size size) {
    final radius = _maxRadius(size) * fraction.clamp(0.0, 1.0);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    return path;
  }

  @override
  bool shouldReclip(covariant _InvertedCircularRevealClipper oldClipper) {
    return oldClipper.fraction != fraction || oldClipper.center != center;
  }
}
