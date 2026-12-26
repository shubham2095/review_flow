import 'package:flutter/material.dart';

import 'login_palette.dart';
import 'soft_surface.dart';

/// The light / dark switch at the top right of the login page.
class LoginThemeToggle extends StatelessWidget {
  const LoginThemeToggle({
    super.key,
    required this.dark,
    required this.onChanged,
  });

  final bool dark;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    return Semantics(
      toggled: dark,
      label: 'Dark mode',
      button: true,
      excludeSemantics: true,
      onTap: () => onChanged(!dark),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!dark),
        child: SizedBox(
          width: 64,
          height: 48,
          child: Center(
            child: SizedBox(
              width: 54,
              height: 28,
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: SoftSurface(inset: true, radius: 14),
                  ),
                  AnimatedAlign(
                    duration: loginMs(context, 280),
                    curve: Curves.easeOutCubic,
                    alignment: dark
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: SoftSurface(
                        circle: true,
                        depth: 0.25,
                        width: 22,
                        height: 22,
                        child: Icon(
                          dark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          size: 13,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
