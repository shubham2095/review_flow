import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'login_palette.dart';
import 'round_arrow_button.dart';

/// The round arrow button with its name written under it ("Send code"). The
/// name can be tapped too, so the target is large and the words are never just
/// decoration. [onPressed] null or [busy] switches both off.
class ArrowAction extends StatelessWidget {
  const ArrowAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon = Icons.arrow_forward_rounded,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final enabled = onPressed != null && !busy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RoundArrowButton(
          onPressed: onPressed,
          busy: busy,
          label: label,
          icon: icon,
        ),
        // The button already says its name to a screen reader.
        ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: p.textMuted,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
