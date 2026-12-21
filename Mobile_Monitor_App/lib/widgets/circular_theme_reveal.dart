import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Hiệu ứng chuyển Light Mode ↔ Dark Mode kiểu Feathered Circle Reveal (mép mờ mềm, có chiều sâu).
/// - Thời lượng mặc định `550ms` với đường cong `Cubic(0.22, 1.0, 0.36, 1.0)` (bung dứt khoát, chậm dần êm ái).
/// - Thay `clipPath` cắt cứng bằng `ShaderMask` (`BlendMode.dstIn` + `ui.Gradient.radial` nội suy C¹ smoothstep
///   với độ rộng mép mờ mềm `68px`), kèm lớp vầng sáng chiều sâu thuần GPU radial shader (không dùng blur nặng)
///   đạt mượt 60fps trên Flutter Web CanvasKit/SkWasm.
/// - Đợi `WidgetsBinding.instance.endOfFrame` trước khi chụp `RepaintBoundary.toImage()` và giải phóng `ui.Image`
///   ở post-frame để an toàn bộ nhớ tuyệt đối.
/// - Tôn trọng Reduced Motion (`reducedMotion || MediaQuery.disableAnimationsOf(context)`): chuyển tức thì.
class CircularThemeReveal extends StatefulWidget {
  /// Đường cong chuẩn `cubic-bezier(0.22, 1, 0.36, 1)`.
  static const Curve revealCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Duration defaultDuration = Duration(milliseconds: 550);
  static const double defaultFeatherWidth = 68.0;

  final Widget child;
  final Duration duration;
  final double featherWidth;

  const CircularThemeReveal({
    super.key,
    required this.child,
    this.duration = defaultDuration,
    this.featherWidth = defaultFeatherWidth,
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
  bool _toDark = true;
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

  @override
  void didUpdateWidget(covariant CircularThemeReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _animCtrl.duration = widget.duration;
    }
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

  /// Kích hoạt chuyển chủ đề với hiệu ứng loang tròn mép mờ mềm từ [globalOrigin].
  /// Nếu [reducedMotion] = true hoặc hệ thống bật Reduced Motion thì chuyển ngay lập tức.
  Future<void> switchTheme({
    required Offset? globalOrigin,
    required bool reducedMotion,
    required VoidCallback onApplyTheme,
    Color? targetBgColor,
    bool? toDark,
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
      // Nếu người dùng đổi theme liên tiếp khi sóng cũ chưa kết thúc -> dọn lớp cũ trước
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
        debugPrint('[ThemeReveal] toImage fallback sang feathered wave: $e');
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
      _toDark = toDark ?? (targetBgColor?.computeLuminance() ?? 0.0) < 0.5;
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

  static double _smoothstep(double x) {
    final c = x.clamp(0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
  }

  static double _maxCornerDistance(Offset center, Size size) {
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Tạo radial alpha mask (`BlendMode.dstIn`) với dải chuyển mượt C¹ rộng [featherWidth] (40–80px):
  /// - Trong tâm (`r <= innerR`): alpha = 0 -> lộ hoàn toàn giao diện theme mới bên dưới.
  /// - Dải mép mờ (`innerR < r < outerR`): alpha tăng êm theo đường cong smoothstep.
  /// - Ngoài mép (`r >= outerR`): alpha = 1 (`TileMode.clamp`) -> giữ nguyên ảnh theme cũ.
  static ui.Shader _buildFeatheredMaskShader({
    required Rect bounds,
    required Offset center,
    required double fraction,
    required double featherWidth,
  }) {
    final c = center + bounds.topLeft;
    final feather = featherWidth.clamp(40.0, 80.0);
    final maxRadius = _maxCornerDistance(center, bounds.size);
    final totalDist = maxRadius + feather;
    final outerR = totalDist * fraction.clamp(0.0, 1.0);
    final innerR = outerR - feather;

    if (outerR <= 0.5) {
      return ui.Gradient.linear(
        bounds.topLeft,
        bounds.bottomRight,
        const [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      );
    }

    if (innerR >= maxRadius) {
      return ui.Gradient.linear(
        bounds.topLeft,
        bounds.bottomRight,
        const [Color(0x00FFFFFF), Color(0x00FFFFFF)],
      );
    }

    // Pha mở đầu (0 < outerR <= feather): tâm loang mở dần từ 1.0 -> 0.0 để không giật ở frame 0
    if (innerR <= 0.0) {
      const sampleStops = <double>[0.0, 0.25, 0.50, 0.75, 1.0];
      final colors = <Color>[
        for (final u in sampleStops)
          Color.fromARGB(
            (_smoothstep(((u * outerR) - innerR) / feather) * 255.0)
                .round()
                .clamp(0, 255),
            255,
            255,
            255,
          ),
      ];
      return ui.Gradient.radial(
        c,
        outerR,
        colors,
        sampleStops,
        TileMode.clamp,
      );
    }

    // Pha lan rộng chính: 6 điểm lấy mẫu smoothstep dọc mép mờ mềm -> loại bỏ hoàn toàn viền cắt cứng
    final uInner = (innerR / outerR).clamp(0.0, 0.998);
    final span = 1.0 - uInner;
    final stops = <double>[];
    final colors = <Color>[];

    if (uInner > 0.001) {
      stops.add(0.0);
      colors.add(const Color(0x00FFFFFF));
    }

    const rampSamples = <double>[0.0, 0.20, 0.40, 0.60, 0.80, 1.0];
    for (final s in rampSamples) {
      final stop = (uInner + s * span).clamp(0.0, 1.0);
      final alpha = (_smoothstep(s) * 255.0).round().clamp(0, 255);
      stops.add(stop);
      colors.add(Color.fromARGB(alpha, 255, 255, 255));
    }

    return ui.Gradient.radial(
      c,
      outerR,
      colors,
      stops,
      TileMode.clamp,
    );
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
                    final rawT = _animCtrl.value.clamp(0.0, 1.0);
                    final easedT =
                        CircularThemeReveal.revealCurve.transform(rawT);
                    final snapshot = _oldThemeSnapshot;
                    if (snapshot != null) {
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (bounds) =>
                                _buildFeatheredMaskShader(
                              bounds: bounds,
                              center: _origin,
                              fraction: easedT,
                              featherWidth: widget.featherWidth,
                            ),
                            child: SizedBox.expand(
                              child: RawImage(
                                image: snapshot,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.low,
                              ),
                            ),
                          ),
                          CustomPaint(
                            painter: _FeatheredEdgeDepthPainter(
                              center: _origin,
                              fraction: easedT,
                              rawProgress: rawT,
                              featherWidth: widget.featherWidth,
                              toDark: _toDark,
                            ),
                          ),
                        ],
                      );
                    }
                    // Vector feathered wave fallback khi trình duyệt không hỗ trợ readback ảnh
                    return CustomPaint(
                      painter: _FallbackFeatheredWavePainter(
                        center: _origin,
                        fraction: easedT,
                        rawProgress: rawT,
                        featherWidth: widget.featherWidth,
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

/// Dải ánh sáng/chiều sâu rất dịu trượt cùng mép mờ mềm bằng 1 radial shader duy nhất (0 blur pass).
class _FeatheredEdgeDepthPainter extends CustomPainter {
  final Offset center;
  final double fraction;
  final double rawProgress;
  final double featherWidth;
  final bool toDark;

  const _FeatheredEdgeDepthPainter({
    required this.center,
    required this.fraction,
    required this.rawProgress,
    required this.featherWidth,
    required this.toDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rawProgress <= 0.005 || rawProgress >= 0.995) return;

    final feather = featherWidth.clamp(40.0, 80.0);
    final maxRadius = CircularThemeRevealState._maxCornerDistance(center, size);
    final outerR = (maxRadius + feather) * fraction.clamp(0.0, 1.0);
    final innerR = outerR - feather;
    if (outerR <= 4.0 || innerR >= maxRadius) return;

    final fadeIn = CircularThemeRevealState._smoothstep(rawProgress / 0.10);
    final fadeOut = math.pow((1.0 - rawProgress).clamp(0.0, 1.0), 1.35);
    final envelope = (fadeIn * fadeOut).clamp(0.0, 1.0);
    if (envelope <= 0.005) return;

    final bandOuter = outerR + feather * 0.25;
    final bandInner = math.max(0.0, innerR - feather * 0.22);
    final uStart = (bandInner / bandOuter).clamp(0.0, 0.92);
    final uMid = (uStart + (1.0 - uStart) * 0.50).clamp(uStart + 0.01, 0.96);
    final uLead = (uMid + (1.0 - uMid) * 0.55).clamp(uMid + 0.01, 0.99);

    final Color auraColor =
        toDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final Color depthTint =
        toDark ? const Color(0xFF0B1120) : const Color(0xFFE0F2FE);

    final stops = <double>[
      if (uStart > 0.001) 0.0,
      uStart,
      uMid,
      uLead,
      1.0,
    ];
    final colors = <Color>[
      if (uStart > 0.001) Colors.transparent,
      Colors.transparent,
      auraColor.withValues(alpha: (toDark ? 0.16 : 0.14) * envelope),
      depthTint.withValues(alpha: (toDark ? 0.10 : 0.12) * envelope),
      Colors.transparent,
    ];

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          bandOuter,
          colors,
          stops,
          TileMode.clamp,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _FeatheredEdgeDepthPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.rawProgress != rawProgress ||
      oldDelegate.center != center ||
      oldDelegate.featherWidth != featherWidth ||
      oldDelegate.toDark != toDark;
}

class _FallbackFeatheredWavePainter extends CustomPainter {
  final Offset center;
  final double fraction;
  final double rawProgress;
  final double featherWidth;
  final Color color;

  const _FallbackFeatheredWavePainter({
    required this.center,
    required this.fraction,
    required this.rawProgress,
    required this.featherWidth,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rawProgress <= 0.005 || rawProgress >= 0.995) return;
    final feather = featherWidth.clamp(40.0, 80.0);
    final maxRadius = CircularThemeRevealState._maxCornerDistance(center, size);
    final outerR = (maxRadius + feather) * fraction.clamp(0.0, 1.0);
    if (outerR <= 2.0) return;

    final fade = math.pow((1.0 - rawProgress).clamp(0.0, 1.0), 1.25).toDouble();
    final innerRatio = ((outerR - feather) / outerR).clamp(0.0, 0.92);
    final midRatio = (innerRatio + (1.0 - innerRatio) * 0.55).clamp(0.02, 0.98);

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          outerR,
          [
            color.withValues(alpha: 0.18 * fade),
            color.withValues(alpha: 0.24 * fade),
            const Color(0xFF3B82F6).withValues(alpha: 0.20 * fade),
            Colors.transparent,
          ],
          [0.0, innerRatio, midRatio, 1.0],
          TileMode.clamp,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _FallbackFeatheredWavePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.rawProgress != rawProgress ||
      oldDelegate.center != center ||
      oldDelegate.color != color;
}
