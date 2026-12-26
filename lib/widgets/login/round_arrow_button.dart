import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'login_palette.dart';
import 'soft_surface.dart';

/// The round "go" button: raised, it sinks a little when pressed, and a gold
/// ring turns around it while [busy]. [onPressed] null (or busy) switches it
/// off. [label] is what a screen reader says.
class RoundArrowButton extends StatefulWidget {
  const RoundArrowButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.busy = false,
    this.icon = Icons.arrow_forward_rounded,
    this.size = 68,
  });

  final VoidCallback? onPressed;
  final String label;
  final bool busy;
  final IconData icon;
  final double size;

  @override
  State<RoundArrowButton> createState() => _RoundArrowButtonState();
}

class _RoundArrowButtonState extends State<RoundArrowButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  @override
  void didUpdateWidget(RoundArrowButton old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy) _syncSpin();
  }

  /// Turns only while busy, and not at all when the phone asks for no motion.
  void _syncSpin() {
    if (widget.busy && !loginReducedMotion(context)) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  bool get _enabled => widget.onPressed != null && !widget.busy;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final size = widget.size;
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      excludeSemantics: true,
      onTap: _enabled ? widget.onPressed : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: _enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: _enabled ? () => setState(() => _down = false) : null,
        onTap: _enabled ? widget.onPressed : null,
        child: SizedBox(
          width: size + 12,
          height: size + 12,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedScale(
                scale: _down ? 0.93 : 1,
                duration: loginMs(context, 120),
                child: SoftSurface(
                  circle: true,
                  depth: _down ? 0.35 : 0.7,
                  width: size,
                  height: size,
                  child: Icon(
                    widget.icon,
                    size: size * 0.38,
                    color: _enabled || widget.busy
                        ? p.text
                        : p.textMuted.withValues(alpha: 0.6),
                  ),
                ),
              ),
              if (widget.busy)
                IgnorePointer(
                  child: RotationTransition(
                    turns: _spin,
                    child: CustomPaint(
                      size: Size.square(size + 10),
                      painter: _BusyRingPainter(p.accent),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusyRingPainter extends CustomPainter {
  _BusyRingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(2),
      -math.pi / 2,
      math.pi * 0.7,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_BusyRingPainter old) => old.color != color;
}
