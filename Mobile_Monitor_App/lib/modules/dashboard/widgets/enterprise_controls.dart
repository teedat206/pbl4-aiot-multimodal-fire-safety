import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

enum EnterpriseButtonVariant {
  primary,
  secondary,
  ghost,
  accentTint,
}

/// Nút bấm chuẩn Enterprise SaaS với phân cấp rõ (Primary / Secondary / Ghost / AccentTint),
/// MouseRegion pointer, hover AnimatedContainer 150ms và press feedback mượt.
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
  });

  @override
  State<EnterpriseButton> createState() => _EnterpriseButtonState();
}

class _EnterpriseButtonState extends State<EnterpriseButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;
    final Color accent = widget.accentColor ?? AppColors.primaryBlue;

    Color bgColor;
    Color borderColor;
    Color fgColor;
    List<BoxShadow>? shadows;

    switch (widget.variant) {
      case EnterpriseButtonVariant.primary:
        bgColor = _pressed
            ? const Color(0xFF1E40AF)
            : _hovered
                ? AppColors.primaryBlueHover
                : accent;
        borderColor = bgColor;
        fgColor = Colors.white;
        shadows = _hovered && !_pressed ? AppShadows.buttonHover : null;
        break;

      case EnterpriseButtonVariant.secondary:
        bgColor = _pressed
            ? const Color(0xFFE2E8F0)
            : _hovered
                ? const Color(0xFFF8FAFC)
                : AppColors.cardBackground;
        borderColor =
            _hovered ? AppColors.borderStrong : AppColors.border;
        fgColor = AppColors.textPrimary;
        shadows = _hovered && !_pressed ? AppShadows.buttonHover : null;
        break;

      case EnterpriseButtonVariant.ghost:
        bgColor = _pressed
            ? const Color(0xFFE2E8F0)
            : _hovered
                ? AppColors.subtleSurface
                : Colors.transparent;
        borderColor = _hovered ? AppColors.border : Colors.transparent;
        fgColor = _hovered ? AppColors.textPrimary : AppColors.textSecondary;
        shadows = null;
        break;

      case EnterpriseButtonVariant.accentTint:
        final double bgAlpha = _pressed
            ? 0.18
            : _hovered || widget.isActive
                ? 0.13
                : 0.07;
        final double borderAlpha =
            _hovered || widget.isActive ? 0.45 : 0.24;
        bgColor = accent.withValues(alpha: bgAlpha);
        borderColor = accent.withValues(alpha: borderAlpha);
        fgColor = accent;
        shadows = _hovered && !_pressed ? AppShadows.buttonHover : null;
        break;
    }

    final EdgeInsetsGeometry pad = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 9, vertical: 5)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 7);
    final double radius = widget.compact ? AppRadius.sm : AppRadius.md;
    final double iconSize = widget.compact ? 13 : 15;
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
          scale: _pressed ? 0.975 : 1.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            padding: pad,
            decoration: BoxDecoration(
              color: enabled ? bgColor : AppColors.subtleSurface,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: enabled ? borderColor : AppColors.border,
                width: 1,
              ),
              boxShadow: enabled ? shadows : null,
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
                    color: enabled ? fgColor : AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                    color: enabled ? fgColor : AppColors.textMuted,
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

/// Nút icon vuông bo góc 8px cho các thao tác gọn (như đóng modal).
class EnterpriseIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;

  const EnterpriseIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 30,
  });

  @override
  State<EnterpriseIconButton> createState() => _EnterpriseIconButtonState();
}

class _EnterpriseIconButtonState extends State<EnterpriseIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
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
          scale: _pressed ? 0.94 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _pressed
                  ? const Color(0xFFE2E8F0)
                  : _hovered
                      ? AppColors.subtleSurface
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: _hovered ? AppColors.border : Colors.transparent,
                width: 1,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: _hovered ? AppColors.textPrimary : AppColors.textSecondary,
            ),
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

/// Chấm tròn trạng thái với vòng pulse lan tỏa mượt mà cho Live / cảnh báo cao (T2–T4).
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
      duration: const Duration(milliseconds: 1700),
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
    return SizedBox(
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
    );
  }
}
