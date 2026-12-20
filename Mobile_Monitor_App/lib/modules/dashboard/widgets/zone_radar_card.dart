import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

/// Sơ đồ mặt bằng giám sát tối giản (2D Floor Plan / Zone Radar) vẽ hoàn toàn bằng
/// CustomPainter + RepaintBoundary theo phong cách bản vẽ kỹ thuật Style 2 (60fps, không BackdropFilter).
class ZoneRadarCard extends StatefulWidget {
  final DashboardController controller;
  final double? height;
  final bool fillHeight;

  const ZoneRadarCard({
    super.key,
    required this.controller,
    this.height = 232,
    this.fillHeight = false,
  });

  @override
  State<ZoneRadarCard> createState() => _ZoneRadarCardState();
}

class _ZoneRadarCardState extends State<ZoneRadarCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  Worker? _motionWorker;
  Worker? _tierWorker;
  int _lastDurationMs = 3000;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    _syncAnimation();
    _motionWorker = ever<bool>(
      widget.controller.reducedMotion,
      (_) => _syncAnimation(),
    );
    _tierWorker = ever<int>(
      widget.controller.currentAiClass,
      (_) => _syncAnimation(),
    );
  }

  void _syncAnimation() {
    if (!mounted) return;
    final reduced = widget.controller.reducedMotion.value;
    final level = widget.controller.currentAiClass.value;
    final int targetMs = level >= 3 ? 1600 : (level == 2 ? 2800 : 3400);

    if (reduced) {
      _anim.stop();
      _anim.value = 0.35;
      return;
    }

    if (targetMs != _lastDurationMs) {
      _lastDurationMs = targetMs;
      _anim.duration = Duration(milliseconds: targetMs);
      if (_anim.isAnimating) {
        _anim.repeat();
      }
    }
    if (!_anim.isAnimating) {
      _anim.repeat();
    }
  }

  @override
  void dispose() {
    _motionWorker?.dispose();
    _tierWorker?.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final p = context.palette;
      final hasData = widget.controller.hasData;
      final level = widget.controller.currentAiClass.value;
      final tier = RiskTierInfo.fromLevel(level);
      final aiDetected = hasData && widget.controller.yoloClass.value > 0;
      final yoloConf = widget.controller.yoloConf.value;
      final deviceId = widget.controller.deviceId.value;
      final reduced = widget.controller.reducedMotion.value;
      final tempRapid = hasData && widget.controller.isTempRapidRise.value;
      final gasRapid = hasData && widget.controller.isGasRapidRise.value;

      final Color activeColor = !hasData
          ? p.textMuted
          : (aiDetected ? AppColors.tier3Danger : tier.accentColor);
      final Color? cardGlow = hasData && (level >= 1 || aiDetected)
          ? activeColor
          : null;

      final Widget canvasArea = RepaintBoundary(
        child: Container(
          decoration: BoxDecoration(
            color: p.isDark ? const Color(0xFF0D1017) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: aiDetected
                  ? AppColors.tier3Danger.withValues(alpha: 0.45)
                  : p.border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: AnimatedBuilder(
            animation: _anim,
            builder: (_, __) {
              return CustomPaint(
                painter: _ZoneRadarPainter(
                  palette: p,
                  hasData: hasData,
                  level: level,
                  aiDetected: aiDetected,
                  yoloClass: widget.controller.yoloClass.value,
                  yoloConf: yoloConf,
                  deviceId: deviceId,
                  tempRapid: tempRapid,
                  gasRapid: gasRapid,
                  reducedMotion: reduced,
                  phase: reduced ? 0.35 : _anim.value,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
      );

      final Widget body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              Icon(
                Icons.radar_rounded,
                size: 15,
                color: activeColor,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Sơ đồ vùng giám sát',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.cardTitle(
                          color: p.textPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'FOV 80°',
                      style: AppTextStyles.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (aiDetected)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: AppColors.tier3Danger.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: AppColors.tier3Danger.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PulsingStatusDot(
                        color: AppColors.tier3Danger,
                        size: 5,
                        pulse: !reduced,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        yoloConf > 0
                            ? 'AI LOCK ${(yoloConf * 100).round()}%'
                            : 'AI LOCK',
                        style: AppTextStyles.mono(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: p.isDark
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: hasData ? tier.bgFor(p) : p.subtleSurface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: hasData ? tier.borderFor(p) : p.border,
                    ),
                  ),
                  child: Text(
                    hasData ? '${tier.code} · ${tier.shortName}' : 'STANDBY',
                    style: AppTextStyles.sans(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: hasData ? tier.textFor(p) : p.textMuted,
                      tabularFigures: true,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.fillHeight || widget.height != null)
            Expanded(child: canvasArea)
          else
            SizedBox(height: 150, child: canvasArea),
          const SizedBox(height: 8),
          // Compact blueprint legend
          Row(
            children: [
              _LegendDot(
                color: hasData ? activeColor : p.textMuted,
                label: deviceId,
                mono: true,
              ),
              const Spacer(),
              _LegendDot(
                color: hasData && (level == 1 || tempRapid)
                    ? AppColors.tier1Heat
                    : p.textMuted,
                label: 'Nhiệt',
              ),
              const SizedBox(width: 10),
              _LegendDot(
                color: hasData && (level == 2 || gasRapid)
                    ? AppColors.tier2Early
                    : p.textMuted,
                label: 'Gas',
              ),
              const SizedBox(width: 10),
              _LegendDot(
                color: aiDetected ? AppColors.tier3Danger : p.textMuted,
                label: 'AI Cam',
              ),
            ],
          ),
        ],
      );

      final card = ExecutiveCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        glowColor: cardGlow,
        pulseAlertBorder: hasData && level == 4,
        reducedMotion: reduced,
        child: body,
      );

      if (widget.fillHeight || widget.height == null) return card;
      return SizedBox(height: widget.height, child: card);
    });
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool mono;

  const _LegendDot({
    required this.color,
    required this.label,
    this.mono = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: mono
              ? AppTextStyles.mono(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                  color: p.textSecondary,
                )
              : AppTextStyles.sans(
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                  color: p.textSecondary,
                ),
        ),
      ],
    );
  }
}

class _ZoneRadarPainter extends CustomPainter {
  final AppPalette palette;
  final bool hasData;
  final int level;
  final bool aiDetected;
  final int yoloClass;
  final double yoloConf;
  final String deviceId;
  final bool tempRapid;
  final bool gasRapid;
  final bool reducedMotion;
  final double phase;

  const _ZoneRadarPainter({
    required this.palette,
    required this.hasData,
    required this.level,
    required this.aiDetected,
    required this.yoloClass,
    required this.yoloConf,
    required this.deviceId,
    required this.tempRapid,
    required this.gasRapid,
    required this.reducedMotion,
    required this.phase,
  });

  Color _tierColor() {
    if (!hasData) return palette.textMuted;
    switch (level) {
      case 0:
        return AppColors.tier0Safe;
      case 1:
        return AppColors.tier1Heat;
      case 2:
        return AppColors.tier2Early;
      case 3:
        return AppColors.tier3Danger;
      case 4:
      default:
        return AppColors.tier4Alarm;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 10 || size.height <= 10) return;

    final Color gridColor = palette.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : const Color(0xFF0F172A).withValues(alpha: 0.055);
    final Color wallColor = palette.isDark
        ? Colors.white.withValues(alpha: 0.24)
        : const Color(0xFF334155).withValues(alpha: 0.36);
    final Color mutedLine = palette.isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF64748B).withValues(alpha: 0.22);

    // 1. Hairline technical grid
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const double step = 18;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 2. Room blueprint perimeter with hinged door opening
    final Rect room = Rect.fromLTRB(
      size.width * 0.08,
      size.height * 0.13,
      size.width * 0.92,
      size.height * 0.87,
    );

    final Color tierCol = _tierColor();
    final Color scanCol = aiDetected ? AppColors.tier3Danger : tierCol;

    // Subtle interior floor tint
    canvas.drawRect(
      room,
      Paint()
        ..color = palette.isDark
            ? Colors.white.withValues(alpha: 0.018)
            : const Color(0xFF0F172A).withValues(alpha: 0.015),
    );

    // Node position: top-left interior mount of room
    final Offset nodePos = Offset(room.left + 14, room.top + 14);
    final double maxRange =
        math.min(room.width * 0.84, room.height * 1.18).clamp(60.0, 260.0);

    // 3. Thermal / Gas zone subtle wash inside the room
    canvas.save();
    canvas.clipRect(room);

    if (hasData && (level == 1 || tempRapid)) {
      final center = Offset(room.left + room.width * 0.54, room.top + room.height * 0.45);
      final r = room.shortestSide * 0.62;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              AppColors.tier1Heat.withValues(alpha: palette.isDark ? 0.22 : 0.16),
              AppColors.tier1Heat.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }

    if (hasData && (level == 2 || gasRapid)) {
      final center = Offset(room.left + room.width * 0.62, room.top + room.height * 0.56);
      final r = room.shortestSide * 0.66;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              AppColors.tier2Early.withValues(alpha: palette.isDark ? 0.24 : 0.17),
              AppColors.tier2Early.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }

    // 4. AI Camera FOV (~80°) translucent gradient sector
    const double fovSweep = 80 * math.pi / 180;
    const double fovStart = 4 * math.pi / 180; // points diagonally across room
    final Rect fovRect = Rect.fromCircle(center: nodePos, radius: maxRange);

    final double fovAlphaInner = !hasData
        ? 0.07
        : (level >= 3 || aiDetected
            ? 0.28
            : (level == 2 ? 0.22 : (level == 1 ? 0.19 : 0.15)));
    final fovPath = Path()
      ..moveTo(nodePos.dx, nodePos.dy)
      ..arcTo(fovRect, fovStart, fovSweep, false)
      ..close();

    canvas.drawPath(
      fovPath,
      Paint()
        ..shader = RadialGradient(
          colors: [
            scanCol.withValues(alpha: fovAlphaInner),
            scanCol.withValues(alpha: fovAlphaInner * 0.35),
            scanCol.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(fovRect),
    );

    // Subtle range arcs inside FOV (33%, 66%, 100%)
    final arcPaint = Paint()
      ..color = scanCol.withValues(alpha: hasData ? 0.22 : 0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (final frac in const [0.35, 0.68, 1.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: nodePos, radius: maxRange * frac),
        fovStart,
        fovSweep,
        false,
        arcPaint,
      );
    }

    // FOV boundary edges
    final edgePaint = Paint()
      ..color = scanCol.withValues(alpha: hasData ? 0.42 : 0.18)
      ..strokeWidth = 1.0;
    for (final ang in [fovStart, fovStart + fovSweep]) {
      canvas.drawLine(
        nodePos,
        Offset(
          nodePos.dx + math.cos(ang) * maxRange,
          nodePos.dy + math.sin(ang) * maxRange,
        ),
        edgePaint,
      );
    }

    // 5. Animated Radar Ripples (T2 slow, T3/T4 faster) & AI LOCK sweep/target
    if (hasData && level >= 2) {
      final int ringCount = level >= 3 ? 3 : 2;
      for (int i = 0; i < ringCount; i++) {
        final double t = reducedMotion
            ? (0.30 + i * 0.28).clamp(0.0, 0.95)
            : (phase + i / ringCount) % 1.0;
        final double radius = 14 + t * (maxRange * 0.92);
        final double opacity = (1.0 - t) * (level >= 3 ? 0.55 : 0.40);
        canvas.drawArc(
          Rect.fromCircle(center: nodePos, radius: radius),
          fovStart,
          fovSweep,
          false,
          Paint()
            ..color = scanCol.withValues(alpha: opacity.clamp(0.0, 1.0))
            ..style = PaintingStyle.stroke
            ..strokeWidth = level >= 3 ? 1.6 : 1.2,
        );
      }
    }

    // Highlighted AI camera beam + target lock reticle when yoloClass > 0
    if (aiDetected) {
      final double sweepNorm = reducedMotion
          ? 0.5
          : (0.5 + 0.38 * math.sin(phase * 2 * math.pi));
      final double beamAngle = fovStart + fovSweep * sweepNorm;
      final Offset target = Offset(
        nodePos.dx + math.cos(beamAngle) * (maxRange * 0.62),
        nodePos.dy + math.sin(beamAngle) * (maxRange * 0.62),
      );

      // Highlighted beam
      canvas.drawLine(
        nodePos,
        Offset(
          nodePos.dx + math.cos(beamAngle) * maxRange,
          nodePos.dy + math.sin(beamAngle) * maxRange,
        ),
        Paint()
          ..color = AppColors.tier3Danger.withValues(alpha: 0.72)
          ..strokeWidth = 1.6,
      );

      // Target reticle brackets
      const double bSize = 9;
      final reticlePaint = Paint()
        ..color = AppColors.tier3Danger
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(
        target,
        bSize,
        reticlePaint..color = AppColors.tier3Danger.withValues(alpha: 0.85),
      );
      canvas.drawCircle(
        target,
        3,
        Paint()..color = AppColors.tier3Danger,
      );

      // AI LOCK callout tag on canvas
      final lockLabel = yoloClass == 1 ? 'AI LOCK · FIRE' : 'AI LOCK · SMOKE';
      _drawTag(
        canvas,
        lockLabel,
        Offset(
          (target.dx + 12).clamp(room.left + 8, room.right - 88),
          (target.dy - 10).clamp(room.top + 8, room.bottom - 20),
        ),
        bg: AppColors.tier3Danger.withValues(alpha: 0.90),
        fg: Colors.white,
      );
    }

    canvas.restore();

    // 6. Draw Room Walls with Architectural Hinged Door on bottom-right
    final double doorWidth = (room.width * 0.16).clamp(24.0, 44.0);
    final double doorLeft = room.right - doorWidth - 16;
    final double doorRight = room.right - 16;

    final wallPaint = Paint()
      ..color = wallColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.square;

    // Top, Left, Right walls
    final wallPath = Path()
      ..moveTo(doorLeft, room.bottom)
      ..lineTo(room.left, room.bottom)
      ..lineTo(room.left, room.top)
      ..lineTo(room.right, room.top)
      ..lineTo(room.right, room.bottom)
      ..lineTo(doorRight, room.bottom);
    canvas.drawPath(wallPath, wallPaint);

    // Door leaf (open inward 90°) + swing arc
    canvas.drawLine(
      Offset(doorLeft, room.bottom),
      Offset(doorLeft, room.bottom - doorWidth),
      Paint()
        ..color = wallColor.withValues(alpha: 0.85)
        ..strokeWidth = 1.4,
    );
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(doorLeft, room.bottom),
        radius: doorWidth,
      ),
      -math.pi / 2,
      math.pi / 2,
      false,
      Paint()
        ..color = mutedLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Subtle interior zone partition guide (dashed-style ticks)
    canvas.drawLine(
      Offset(room.right - room.width * 0.28, room.top),
      Offset(room.right - room.width * 0.28, room.top + room.height * 0.22),
      Paint()
        ..color = mutedLine
        ..strokeWidth = 1.0,
    );

    // Blueprint room labels (ZONE-A1 dùng JetBrains Mono, chữ tiếng Việt dùng Be Vietnam Pro)
    _drawLabel(
      canvas,
      'ZONE-A1',
      Offset(room.right - 6, room.top + 6),
      alignRight: true,
      color: palette.textMuted.withValues(alpha: 0.78),
      fontSize: 8.5,
      mono: true,
    );
    _drawLabel(
      canvas,
      'CỬA',
      Offset(doorLeft + doorWidth * 0.5 - 8, room.bottom + 2),
      color: palette.textMuted.withValues(alpha: 0.75),
      fontSize: 8.0,
      mono: false,
    );

    // 7. Node esp32-s3-001 marker with breathing halo
    final double breath = reducedMotion
        ? 0.5
        : (0.5 + 0.5 * math.sin(phase * 2 * math.pi));
    if (hasData) {
      canvas.drawCircle(
        nodePos,
        8.5 + breath * 4.5,
        Paint()
          ..color = scanCol.withValues(alpha: (0.28 - breath * 0.14).clamp(0.05, 0.35)),
      );
    }
    canvas.drawCircle(
      nodePos,
      5.5,
      Paint()..color = palette.isDark ? const Color(0xFF0D1017) : Colors.white,
    );
    canvas.drawCircle(
      nodePos,
      4.0,
      Paint()..color = scanCol,
    );

    // Node tag right beside sensor corner
    _drawTag(
      canvas,
      deviceId,
      Offset(nodePos.dx + 10, nodePos.dy - 8),
      bg: palette.isDark
          ? const Color(0xCC151821)
          : const Color(0xE6FFFFFF),
      fg: palette.textPrimary,
      border: scanCol.withValues(alpha: 0.5),
    );
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset pos, {
    required Color color,
    double fontSize = 8.5,
    bool alignRight = false,
    bool mono = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: mono
            ? AppTextStyles.mono(
                fontSize: fontSize,
                fontWeight: FontWeight.w500,
                color: color,
                letterSpacing: 0.4,
              )
            : AppTextStyles.sans(
                fontSize: fontSize,
                fontWeight: FontWeight.w500,
                color: color,
                letterSpacing: 0.3,
              ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final drawOffset =
        alignRight ? Offset(pos.dx - tp.width, pos.dy) : pos;
    tp.paint(canvas, drawOffset);
  }

  void _drawTag(
    Canvas canvas,
    String text,
    Offset pos, {
    required Color bg,
    required Color fg,
    Color? border,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: AppTextStyles.mono(
          fontSize: 8.5,
          fontWeight: FontWeight.w600,
          color: fg,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pos.dx, pos.dy, tp.width + 10, tp.height + 5),
      const Radius.circular(4),
    );
    canvas.drawRRect(rrect, Paint()..color = bg);
    if (border != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
    }
    tp.paint(canvas, Offset(pos.dx + 5, pos.dy + 2.5));
  }

  @override
  bool shouldRepaint(covariant _ZoneRadarPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.level != level ||
        oldDelegate.hasData != hasData ||
        oldDelegate.aiDetected != aiDetected ||
        oldDelegate.yoloClass != yoloClass ||
        oldDelegate.yoloConf != yoloConf ||
        oldDelegate.tempRapid != tempRapid ||
        oldDelegate.gasRapid != gasRapid ||
        oldDelegate.reducedMotion != reducedMotion ||
        oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.deviceId != deviceId;
  }
}
