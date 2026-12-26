import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'drawn_check.dart';
import 'login_palette.dart';
import 'soft_surface.dart';

/// The round mark above the form: a raised disc with an icon, and a gold arc
/// around it that fills as the person moves through the steps. When [success]
/// is true the arc is full and a check draws itself. Decoration only (it is
/// not a fingerprint reader).
class RingBadge extends StatelessWidget {
  const RingBadge({
    super.key,
    required this.progress,
    this.success = false,
    this.icon = Icons.fingerprint_rounded,
    this.size = 104,
  });

  /// 0 to 1.
  final double progress;
  final bool success;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final shown = success ? 1.0 : progress.clamp(0.0, 1.0);
    final badge = SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: shown),
            duration: loginMs(context, 650),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CustomPaint(
              size: Size.square(size),
              painter: _RingPainter(
                progress: v,
                track: p.textMuted.withValues(alpha: 0.22),
                arc: p.accent,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.17),
            child: SoftSurface(
              circle: true,
              depth: 0.6,
              child: Center(
                child: AnimatedSwitcher(
                  duration: loginMs(context, 300),
                  child: success
                      ? DrawnCheck(
                          key: const ValueKey('check'),
                          color: p.accent,
                          size: size * 0.36,
                          strokeWidth: 4.5,
                        )
                      : Icon(
                          icon,
                          key: const ValueKey('icon'),
                          size: size * 0.38,
                          color: p.text,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return success
        ? Semantics(label: 'Signed in', excludeSemantics: true, child: badge)
        : ExcludeSemantics(child: badge);
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.arc,
  });

  final double progress;
  final Color track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2 + 1);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.track != track || old.arc != arc;
}
