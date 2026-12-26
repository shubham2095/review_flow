import 'package:flutter/material.dart';

// The look of the login page: soft, raised surfaces in the Eydia colours
// (royal indigo and gold), in a light and a dark version. Only the login page
// uses these; nothing here touches the sign-in logic.

/// The colours of one version (light or dark) of the login page.
class LoginPalette {
  const LoginPalette({
    required this.isDark,
    required this.background,
    required this.card,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.accentDeep,
    required this.onAccentDeep,
    required this.lightShadow,
    required this.darkShadow,
    required this.success,
    required this.error,
  });

  final bool isDark;

  /// Behind everything, and the colour of the raised surfaces.
  final Color background;
  final Color card;
  final Color text;

  /// Secondary text (4.5:1 or better on [card]).
  final Color textMuted;

  /// Gold: the progress arc, the active dot, the check.
  final Color accent;

  /// Royal indigo: filled pills and strong marks.
  final Color accentDeep;
  final Color onAccentDeep;

  /// The two shadows of a raised surface: the highlight (top left) and the
  /// shade (bottom right).
  final Color lightShadow;
  final Color darkShadow;
  final Color success;
  final Color error;

  static const light = LoginPalette(
    isDark: false,
    background: Color(0xFFE6E9F3),
    card: Color(0xFFECEFF8),
    text: Color(0xFF1B2437),
    textMuted: Color(0xFF55617A),
    accent: Color(0xFFA17800),
    accentDeep: Color(0xFF1E2A6B),
    onAccentDeep: Colors.white,
    lightShadow: Colors.white,
    darkShadow: Color(0xFFC2C9DE),
    success: Color(0xFF1B7F46),
    error: Color(0xFFC62828),
  );

  static const dark = LoginPalette(
    isDark: true,
    background: Color(0xFF0E1530),
    card: Color(0xFF131C3E),
    text: Color(0xFFF2F4FB),
    textMuted: Color(0xFFA9B3D0),
    accent: Color(0xFFE5C158),
    accentDeep: Color(0xFF3B4FBF),
    onAccentDeep: Colors.white,
    lightShadow: Color(0xFF1D2958),
    darkShadow: Color(0xFF070B1C),
    success: Color(0xFF4CD08A),
    error: Color(0xFFFF8A80),
  );
}

/// Gives the login widgets below it their palette.
class LoginTheme extends InheritedWidget {
  const LoginTheme({super.key, required this.palette, required super.child});

  final LoginPalette palette;

  /// The palette in force; the light one when none is set.
  static LoginPalette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LoginTheme>()?.palette ??
      LoginPalette.light;

  @override
  bool updateShouldNotify(LoginTheme oldWidget) => palette != oldWidget.palette;
}

/// The two shadows that make a surface look raised.
List<BoxShadow> raisedShadows(LoginPalette p, {double depth = 1}) => [
  BoxShadow(
    color: p.darkShadow.withValues(alpha: p.isDark ? 0.9 : 0.85),
    offset: Offset(8 * depth, 8 * depth),
    blurRadius: 18 * depth,
  ),
  BoxShadow(
    color: p.lightShadow.withValues(alpha: p.isDark ? 0.75 : 1),
    offset: Offset(-8 * depth, -8 * depth),
    blurRadius: 18 * depth,
  ),
];

/// True when the phone asks for no animation (accessibility setting).
bool loginReducedMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

/// [ms] milliseconds, or none when the phone asks for no animation.
Duration loginMs(BuildContext context, int ms) =>
    loginReducedMotion(context) ? Duration.zero : Duration(milliseconds: ms);
