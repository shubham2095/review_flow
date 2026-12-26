import 'package:flutter/material.dart';

import 'login_palette.dart';

/// A soft surface: raised (a card, a button) or sunk in (a field, a track).
class SoftSurface extends StatelessWidget {
  const SoftSurface({
    super.key,
    this.child,
    this.radius = 24,
    this.circle = false,
    this.inset = false,
    this.depth = 1,
    this.padding,
    this.width,
    this.height,
  });

  final Widget? child;
  final double radius;
  final bool circle;

  /// Sunk in instead of raised.
  final bool inset;

  /// 1 is a card; use less for small things like a switch knob.
  final double depth;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final BoxDecoration decoration;
    if (inset) {
      decoration = BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            p.darkShadow.withValues(alpha: p.isDark ? 0.8 : 0.45),
            p.card,
          ],
        ),
        border: Border.all(
          color: p.lightShadow.withValues(alpha: p.isDark ? 0.5 : 0.9),
        ),
      );
    } else {
      decoration = BoxDecoration(
        color: p.card,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        boxShadow: raisedShadows(p, depth: depth),
      );
    }
    return AnimatedContainer(
      duration: loginMs(context, 300),
      width: width,
      height: height,
      padding: padding,
      decoration: decoration,
      child: child,
    );
  }
}
