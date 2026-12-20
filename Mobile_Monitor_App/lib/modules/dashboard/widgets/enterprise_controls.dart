import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

enum EnterpriseButtonVariant {
  primary,
  secondary,
  ghost,
  accentTint,
  danger,
}

/// Wordmark kỹ thuật tối giản: `PBL4` (đậm) + `FIRE SAFETY` (mảnh, in hoa, giãn chữ)
/// kèm chấm tín hiệu nhỏ (không dùng ô vuông đen nhét icon mặc định).
class BrandWordmark extends StatelessWidget {
  final Color statusColor;
  final bool pulse;
  final bool compact;
  final bool reducedMotion;

  const BrandWordmark({
    super.key,
    required this.statusColor,
    this.pulse = false,
    this.compact = false,
    this.reducedMotion = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'P4',
            style: AppTextStyles.sans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 3),
          PulsingStatusDot(
            color: statusColor,
            size: 6,
            pulse: pulse && !reducedMotion,
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'PBL4',
          style: AppTextStyles.sans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        Container(
          width: 1,
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          color: p.borderHover,
        ),
        Flexible(
          child: Text(
            'FIRE SAFETY',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.sans(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: p.textSecondary,
              letterSpacing: 1.4,
            ),
          ),
        ),
        const SizedBox(width: 6),
        PulsingStatusDot(
          color: statusColor,
          size: 6,
          pulse: pulse && !reducedMotion,
        ),
      ],
    );
  }
}

/// Thẻ giao diện Sleek Dark Executive (hoặc Light Mode) với:
/// - Gradient nền tối `#1C202B -> #171A23` (Dark) / `#FFFFFF` (Light)
/// - Hover sáng nhẹ viền `1px` + đổi sắc độ (`150ms`, `Curves.easeOutCubic`)
/// - Press scale `0.98` (`90ms`) khi có `onTap`
/// - Semantic Glowing Edge (`glowColor`) chuyển mượt trong `300ms`
/// - Tùy chọn `pulseAlertBorder` cho trạng thái khẩn cấp `T4`
class ExecutiveCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? glowColor;
  final bool pulseAlertBorder;
  final bool reducedMotion;
  final double radius;

  const ExecutiveCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.glowColor,
    this.pulseAlertBorder = false,
    this.reducedMotion = false,
    this.radius = AppRadius.card,
  });

  @override
  State<ExecutiveCard> createState() => _ExecutiveCardState();
}

class _ExecutiveCardState extends State<ExecutiveCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  AnimationController? _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant ExecutiveCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulseAlertBorder != widget.pulseAlertBorder ||
        oldWidget.reducedMotion != widget.reducedMotion) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    final shouldPulse = widget.pulseAlertBorder && !widget.reducedMotion;
    if (shouldPulse) {
      _pulseCtrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      );
      if (!_pulseCtrl!.isAnimating) {
        _pulseCtrl!.repeat(reverse: true);
      }
    } else {
      _pulseCtrl?.stop();
      _pulseCtrl?.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final interactive = widget.onTap != null;
    final glow = widget.glowColor;
    final animDur = widget.reducedMotion
        ? Duration.zero
        : (glow != null
            ? const Duration(milliseconds: 300)
            : const Duration(milliseconds: 150));

    Widget buildBody(double pulseFactor) {
      final Color effectiveBorder = glow != null
          ? glow.withValues(
              alpha: widget.pulseAlertBorder
                  ? (0.48 + pulseFactor * 0.42)
                  : (_hovered ? 0.65 : 0.42),
            )
          : (_hovered && interactive ? p.borderHover : p.border);

      final List<BoxShadow> shadows = glow != null
          ? p.glowingEdgeShadow(
              glow,
              intensity: widget.pulseAlertBorder
                  ? (0.85 + pulseFactor * 0.55)
                  : (_hovered ? 1.2 : 0.9),
            )
          : (_hovered && interactive ? p.cardHoverShadow : p.cardShadow);

      final Gradient bgGradient = _hovered && interactive
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: p.isDark
                  ? const [Color(0xFF212634), Color(0xFF1A1E29)]
                  : const [Color(0xFFFFFFFF), Color(0xFFF6F8FC)],
            )
          : p.cardGradient;

      return AnimatedContainer(
        duration: animDur,
        curve: Curves.easeOutCubic,
        padding: widget.padding,
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(
            color: effectiveBorder,
            width: glow != null ? 1.15 : 1.0,
          ),
          boxShadow: shadows,
        ),
        child: widget.child,
      );
    }

    Widget card = (_pulseCtrl != null &&
            widget.pulseAlertBorder &&
            !widget.reducedMotion)
        ? RepaintBoundary(
            child: AnimatedBuilder(
              animation: _pulseCtrl!,
              builder: (_, __) => buildBody(
                Curves.easeInOut.transform(_pulseCtrl!.value),
              ),
            ),
          )
        : buildBody(0.0);

    if (!interactive) return card;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: card,
        ),
      ),
    );
  }
}

/// Cung tròn phát sáng mượt (Arc Gauge) vẽ bằng CustomPainter + TweenAnimationBuilder + RepaintBoundary
class ArcGaugeWidget extends StatelessWidget {
  final double progress; // 0.0 .. 1.0
  final Color color;
  final String centerLabel;
  final String? centerSubLabel;
  final double size;
  final double strokeWidth;
  final bool glow;
  final bool reducedMotion;

  const ArcGaugeWidget({
    super.key,
    required this.progress,
    required this.color,
    required this.centerLabel,
    this.centerSubLabel,
    this.size = 76,
    this.strokeWidth = 6.5,
    this.glow = true,
    this.reducedMotion = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final clamped = progress.clamp(0.0, 1.0);

    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: clamped),
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          builder: (_, animatedProgress, __) {
            return CustomPaint(
              painter: _ArcGaugePainter(
                progress: animatedProgress,
                color: color,
                trackColor: p.arcTrack,
                strokeWidth: strokeWidth,
                glow: glow && p.isDark,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerLabel,
                      style: AppTextStyles.numeric(
                        fontSize: size >= 74 ? 13 : 11.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        height: 1.1,
                      ),
                    ),
                    if (centerSubLabel != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        centerSubLabel!,
                        style: AppTextStyles.sans(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w400,
                          color: p.textMuted,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ArcGaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final bool glow;

  const _ArcGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.glow,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Cung 240 độ từ 150° đến 390° (hở gọn ở đáy như đồng hồ kỹ thuật)
    const double startAngle = 150 * math.pi / 180;
    const double sweepTotal = 240 * math.pi / 180;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

    if (progress <= 0.002) return;

    final sweepActive = sweepTotal * progress;

    // Ánh sáng tỏa dịu (chỉ vẽ khi Dark Mode để tạo chất liệu Glowing Edge tiết chế)
    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 4.5
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
      canvas.drawArc(rect, startAngle, sweepActive, false, glowPaint);
    }

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepActive, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _ArcGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.glow != glow;
  }
}

/// Shimmer tối giản tinh tế thay cho dòng chữ chờ lặp lại khi chưa có gói dữ liệu Backend
class ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  final bool reducedMotion;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 6,
    this.reducedMotion = false,
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ShimmerBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reducedMotion != widget.reducedMotion) {
      _sync();
    }
  }

  void _sync() {
    if (!widget.reducedMotion) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      );
      if (!_ctrl!.isAnimating) _ctrl!.repeat();
    } else {
      _ctrl?.stop();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (widget.reducedMotion || _ctrl == null) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: p.shimmerBase,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl!,
        builder: (_, __) {
          final slide = (_ctrl!.value * 2.4) - 1.2;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(slide - 0.6, 0),
                end: Alignment(slide + 0.6, 0),
                colors: [
                  p.shimmerBase,
                  p.shimmerHighlight,
                  p.shimmerBase,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Bộ lọc chuỗi dạng Flat Tab / Segmented Control có vạch chỉ báo mảnh 2px trượt mượt
/// (thay thế hoàn toàn 4 nút viên thuốc pastel cũ).
class SegmentedChannelTab extends StatefulWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final bool reducedMotion;

  const SegmentedChannelTab({
    super.key,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.reducedMotion = false,
  });

  @override
  State<SegmentedChannelTab> createState() => _SegmentedChannelTabState();
}

class _SegmentedChannelTabState extends State<SegmentedChannelTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dur = widget.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: dur,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered && !widget.selected
                ? p.hoverSurface.withValues(alpha: 0.6)
                : Colors.transparent,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: dur,
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: widget.selected
                          ? widget.color
                          : p.textMuted.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.label,
                    style: AppTextStyles.sans(
                      fontSize: 11.5,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      color: widget.selected
                          ? p.textPrimary
                          : (_hovered ? p.textPrimary : p.textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              AnimatedContainer(
                duration: dur,
                curve: Curves.easeOutCubic,
                height: 2,
                width: widget.selected ? 42 : 0,
                decoration: BoxDecoration(
                  color: widget.selected ? widget.color : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút bấm chuẩn Executive (tự động thích ứng Dark / Light, hover 150ms, press scale 0.98)
class EnterpriseButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EnterpriseButtonVariant variant;
  final Color? accentColor;
  final bool compact;
  final bool isActive;
  final String? tooltip;
  final bool reducedMotion;

  const EnterpriseButton({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.variant = EnterpriseButtonVariant.secondary,
    this.accentColor,
    this.compact = false,
    this.isActive = false,
    this.tooltip,
    this.reducedMotion = false,
  });

  @override
  State<EnterpriseButton> createState() => _EnterpriseButtonState();
}

class _EnterpriseButtonState extends State<EnterpriseButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool enabled = widget.onTap != null;
    final Color accent = widget.accentColor ?? p.accent;

    Color bgColor;
    Color borderColor;
    Color fgColor;

    switch (widget.variant) {
      case EnterpriseButtonVariant.primary:
        bgColor = _pressed
            ? accent.withValues(alpha: 0.82)
            : _hovered
                ? accent.withValues(alpha: 0.92)
                : accent;
        borderColor = bgColor;
        fgColor = Colors.white;
        break;

      case EnterpriseButtonVariant.danger:
        const red = AppColors.tier3Danger;
        bgColor = _pressed
            ? red.withValues(alpha: 0.22)
            : _hovered
                ? red.withValues(alpha: 0.16)
                : red.withValues(alpha: 0.10);
        borderColor = red.withValues(alpha: _hovered ? 0.55 : 0.32);
        fgColor = p.isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626);
        break;

      case EnterpriseButtonVariant.secondary:
        bgColor = _pressed
            ? p.hoverSurface
            : _hovered
                ? p.hoverSurface
                : p.subtleSurface;
        borderColor = _hovered ? p.borderHover : p.border;
        fgColor = p.textPrimary;
        break;

      case EnterpriseButtonVariant.ghost:
        bgColor = _pressed
            ? p.hoverSurface
            : _hovered
                ? p.subtleSurface
                : Colors.transparent;
        borderColor = _hovered ? p.border : Colors.transparent;
        fgColor = _hovered ? p.textPrimary : p.textSecondary;
        break;

      case EnterpriseButtonVariant.accentTint:
        final double bgAlpha = _pressed
            ? 0.20
            : _hovered || widget.isActive
                ? 0.15
                : 0.09;
        final double borderAlpha =
            _hovered || widget.isActive ? 0.48 : 0.26;
        bgColor = accent.withValues(alpha: bgAlpha);
        borderColor = accent.withValues(alpha: borderAlpha);
        fgColor = p.isDark ? accent : accent;
        break;
    }

    final EdgeInsetsGeometry pad = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5)
        : const EdgeInsets.symmetric(horizontal: 13, vertical: 8);
    final double radius = widget.compact ? AppRadius.sm : AppRadius.md;
    final double iconSize = widget.compact ? 13.5 : 15;
    final double fontSize = widget.compact ? 11.5 : 12.5;

    Widget content = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled
          ? (_) => setState(() {
                _hovered = false;
                _pressed = false;
              })
          : null,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: widget.reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            padding: pad,
            decoration: BoxDecoration(
              color: enabled ? bgColor : p.subtleSurface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: enabled ? borderColor : p.border,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.leading != null) ...[
                  widget.leading!,
                  const SizedBox(width: 6),
                ] else if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: iconSize,
                    color: enabled ? fgColor : p.textMuted,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: AppTextStyles.sans(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    color: enabled ? fgColor : p.textMuted,
                    height: 1.15,
                  ),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 6),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }
    return content;
  }
}

/// Nút icon vuông bo góc 8px cho Topbar / đóng modal / thao tác nhanh
class EnterpriseIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final bool active;
  final Color? activeColor;
  final bool reducedMotion;

  const EnterpriseIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 34,
    this.active = false,
    this.activeColor,
    this.reducedMotion = false,
  });

  @override
  State<EnterpriseIconButton> createState() => _EnterpriseIconButtonState();
}

class _EnterpriseIconButtonState extends State<EnterpriseIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Color accent = widget.activeColor ?? p.accent;

    final Color bgColor = _pressed
        ? p.hoverSurface
        : widget.active
            ? accent.withValues(alpha: 0.14)
            : _hovered
                ? p.subtleSurface
                : Colors.transparent;

    final Color borderColor = widget.active
        ? accent.withValues(alpha: 0.35)
        : (_hovered ? p.borderHover : p.border.withValues(alpha: 0.0));

    final Color iconColor = widget.active
        ? accent
        : (_hovered ? p.textPrimary : p.textSecondary);

    Widget child = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: widget.reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Icon(widget.icon, size: 17, color: iconColor),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      child = Tooltip(message: widget.tooltip!, child: child);
    }
    return child;
  }
}

/// Chấm tròn trạng thái với vòng pulse dịu (chu kỳ 2s), bọc RepaintBoundary tối ưu 60fps
class PulsingStatusDot extends StatefulWidget {
  final Color color;
  final double size;
  final bool pulse;

  const PulsingStatusDot({
    super.key,
    required this.color,
    this.size = 8,
    this.pulse = true,
  });

  @override
  State<PulsingStatusDot> createState() => _PulsingStatusDotState();
}

class _PulsingStatusDotState extends State<PulsingStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    if (widget.pulse) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PulsingStatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.pulse && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double boxSize = widget.size * 2.2;
    return RepaintBoundary(
      child: SizedBox(
        width: boxSize,
        height: boxSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.pulse)
              AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  final t = Curves.easeOut.transform(_controller.value);
                  return Container(
                    width: widget.size * (1.0 + t * 1.25),
                    height: widget.size * (1.0 + t * 1.25),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: (1.0 - t) * 0.45),
                    ),
                  );
                },
              ),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
