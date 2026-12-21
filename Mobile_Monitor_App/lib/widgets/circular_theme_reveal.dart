import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Hiệu ứng chuyển Light Mode ↔ Dark Mode kiểu Circular Reveal (loang tròn ~480ms từ vị trí nút bấm).
/// - Đợi `WidgetsBinding.instance.endOfFrame` trước khi chụp `RepaintBoundary.toImage()`
///   để không bao giờ bị lỗi `debugNeedsPaint == true` sau `onTapUp` của nút bấm trên Flutter Web.
/// - Dùng 1 `CustomPainter` duy nhất (`clipPath` evenOdd + `drawImageRect` + viền sáng dẫn sóng)
///   đạt 60fps trên CanvasKit/SkWasm, tự giải phóng `ui.Image` ở post-frame để tránh race texture.
/// - Tôn trọng Reduced Motion (`reducedMotion || MediaQuery.disableAnimationsOf(context)`): chuyển tức thì.
class CircularThemeReveal extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const CircularThemeReveal({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 480),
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
  Color? _fallbackWaveColor;
  Offset _origin = Offset.zero;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _clearOverlay();
        }
      });
  }

  void _disposeImageDeferred(ui.Image? img) {
    if (img == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        img.dispose();
      } catch (_) {}
    });
  }

  void _clearOverlay() {
    final old = _oldThemeSnapshot;
    _oldThemeSnapshot = null;
    _fallbackWaveColor = null;
    if (mounted) {
      setState(() {});
    }
    _disposeImageDeferred(old);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    final old = _oldThemeSnapshot;
    _oldThemeSnapshot = null;
    old?.dispose();
    super.dispose();
  }

  /// Kích hoạt chuyển chủ đề với hiệu ứng loang tròn từ [globalOrigin].
  /// Nếu [reducedMotion] = true hoặc hệ thống bật Reduced Motion thì chuyển ngay lập tức.
  Future<void> switchTheme({
    required Offset? globalOrigin,
    required bool reducedMotion,
    required VoidCallback onApplyTheme,
    Color? targetBgColor,
  }) async {
    final effectiveReduced =
        reducedMotion || MediaQuery.disableAnimationsOf(context);
    if (effectiveReduced) {
      _animCtrl.stop();
      _clearOverlay();
      onApplyTheme();
      return;
    }
    if (_isCapturing) return;
    _isCapturing = true;

    try {
      // Nếu người dùng bấm đổi lần nữa khi sóng cũ đang chạy -> dọn lớp cũ trước khi chụp mới
      if (_animCtrl.isAnimating ||
          _oldThemeSnapshot != null ||
          _fallbackWaveColor != null) {
        _animCtrl.stop();
        _clearOverlay();
      }

      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
      // Đảm bảo frame hiện tại (sau onTapUp của nút bấm) đã paint hoàn tất trước khi chụp ảnh
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      final renderObj = _boundaryKey.currentContext?.findRenderObject();
      if (renderObj is! RenderRepaintBoundary || !renderObj.hasSize) {
        onApplyTheme();
        return;
      }

      final boxSize = renderObj.size;
      final localOrigin = globalOrigin != null
          ? renderObj.globalToLocal(globalOrigin)
          : Offset(boxSize.width - 100, 28);

      ui.Image? captured;
      try {
        captured = await renderObj.toImage(pixelRatio: dpr);
      } catch (e) {
        debugPrint('[ThemeReveal] toImage fallback sang vector wave: $e');
        captured = null;
      }

      if (!mounted) {
        captured?.dispose();
        return;
      }

      final prev = _oldThemeSnapshot;
      _oldThemeSnapshot = captured;
      _fallbackWaveColor = captured == null
          ? (targetBgColor ?? const Color(0xFF3B82F6))
          : null;
      _origin = localOrigin;
      _animCtrl.value = 0.0;

      setState(() {});
      _disposeImageDeferred(prev);
      onApplyTheme();
      _animCtrl.forward(from: 0.0);
    } catch (e) {
      debugPrint('[ThemeReveal] fallback chuyển tức thì: $e');
      _clearOverlay();
      onApplyTheme();
    } finally {
      _isCapturing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasOverlay =
        _oldThemeSnapshot != null || _fallbackWaveColor != null;

    return Stack(
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (hasOverlay)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _animCtrl,
                  builder: (_, __) {
                    final t = Curves.easeInOutCubic.transform(_animCtrl.value);
                    final snapshot = _oldThemeSnapshot;
                    if (snapshot != null) {
                      return CustomPaint(
                        painter: _CircularRevealImagePainter(
                          snapshot: snapshot,
                          center: _origin,
                          fraction: t,
                        ),
                      );
                    }
                    // Vector wave fallback khi trình duyệt không hỗ trợ readback ảnh
                    return CustomPaint(
                      painter: _FallbackWavePainter(
                        center: _origin,
                        fraction: t,
                        color: _fallbackWaveColor!,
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

/// Vẽ lớp ảnh theme cũ với 1 lỗ tròn nở dần từ [center] (để lộ theme mới tức thì bên dưới)
/// kèm viền sáng mảnh dọc mép sóng tròn.
class _CircularRevealImagePainter extends CustomPainter {
  final ui.Image snapshot;
  final Offset center;
  final double fraction;

  const _CircularRevealImagePainter({
    required this.snapshot,
    required this.center,
    required this.fraction,
  });

  double _maxRadius(Size size) {
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final clamped = fraction.clamp(0.0, 1.0);
    if (clamped >= 1.0) return;

    final maxRadius = _maxRadius(size);
    final radius = maxRadius * clamped;
    final src = Rect.fromLTWH(
      0,
      0,
      snapshot.width.toDouble(),
      snapshot.height.toDouble(),
    );
    final dst = Offset.zero & size;
    final imgPaint = Paint()..filterQuality = FilterQuality.low;

    if (radius <= 0.5) {
      canvas.drawImageRect(snapshot, src, dst, imgPaint);
      return;
    }

    final clipPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(dst)
      ..addOval(Rect.fromCircle(center: center, radius: radius));

    canvas.save();
    canvas.clipPath(clipPath);
    canvas.drawImageRect(snapshot, src, dst, imgPaint);
    canvas.restore();

    // Viền sáng tinh tế dọc mép sóng tròn đang lan ra
    if (clamped > 0.01 && clamped < 0.99) {
      final fade = (1.0 - clamped).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0xFF3B82F6).withValues(alpha: 0.14 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.0,
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0xFF3B82F6).withValues(alpha: 0.42 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircularRevealImagePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.center != center ||
      oldDelegate.snapshot != snapshot;
}

class _FallbackWavePainter extends CustomPainter {
  final Offset center;
  final double fraction;
  final Color color;

  const _FallbackWavePainter({
    required this.center,
    required this.fraction,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final radius = math.sqrt(dx * dx + dy * dy) * fraction;
    final fade = (1.0 - fraction).clamp(0.0, 1.0);

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = color.withValues(alpha: 0.25 * fade),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF3B82F6).withValues(alpha: 0.55 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _FallbackWavePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.center != center ||
      oldDelegate.color != color;
}
