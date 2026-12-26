import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'login_palette.dart';
import 'soft_surface.dart';

/// What the code pills show.
enum CodePillsState { idle, checking, error, success }

/// A verification code as two pills of three digits ("482 – 961"). A pill
/// turns dark when it holds a digit, digits roll in as they are typed, a wrong
/// code shakes the pills and turns the dash into a red "!", and a right code
/// lets them shrink away (the screen then shows the check). Display only: the
/// typing happens in a text field the screen keeps.
class CodePills extends StatefulWidget {
  const CodePills({
    super.key,
    required this.value,
    this.length = 6,
    this.state = CodePillsState.idle,
    this.active = true,
  });

  final String value;
  final int length;
  final CodePillsState state;

  /// Whether the code field has the focus (marks the next empty place).
  final bool active;

  @override
  State<CodePills> createState() => _CodePillsState();
}

class _CodePillsState extends State<CodePills>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(CodePills old) {
    super.didUpdateWidget(old);
    if (widget.state == CodePillsState.error &&
        old.state != CodePillsState.error &&
        !loginReducedMotion(context)) {
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final half = widget.length ~/ 2;
    final error = widget.state == CodePillsState.error;
    final success = widget.state == CodePillsState.success;
    final text = widget.value;
    final next = text.length < widget.length ? text.length : -1;

    Widget group(int from, int to) {
      final filled = text.length > from;
      final pill = AnimatedContainer(
        duration: loginMs(context, 250),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        height: 56,
        decoration: filled
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: error ? p.error.withValues(alpha: 0.9) : p.accentDeep,
                boxShadow: raisedShadows(p, depth: 0.3),
              )
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = from; i < to; i++)
              Expanded(
                child: _Cell(
                  char: i < text.length ? text[i] : '',
                  next: widget.active && i == next,
                  onDark: filled,
                ),
              ),
          ],
        ),
      );
      return Stack(
        children: [
          if (!filled)
            const Positioned.fill(child: SoftSurface(inset: true, radius: 28)),
          pill,
        ],
      );
    }

    final row = Row(
      children: [
        Expanded(child: group(0, half)),
        SizedBox(
          width: 26,
          child: Center(
            child: AnimatedSwitcher(
              duration: loginMs(context, 200),
              child: error
                  ? Text(
                      '!',
                      key: const ValueKey('bang'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: p.error,
                      ),
                    )
                  : Text(
                      '–',
                      key: const ValueKey('dash'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: p.textMuted,
                      ),
                    ),
            ),
          ),
        ),
        Expanded(child: group(half, widget.length)),
      ],
    );

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            math.sin(_shake.value * math.pi * 6) * 9 * (1 - _shake.value),
            0,
          ),
          child: child,
        ),
        child: AnimatedScale(
          scale: success ? 0.7 : 1,
          duration: loginMs(context, 350),
          curve: Curves.easeInCubic,
          child: AnimatedOpacity(
            opacity: success ? 0 : 1,
            duration: loginMs(context, 350),
            child: SizedBox(height: 56, child: row),
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.char, required this.next, required this.onDark});

  final String char;
  final bool next;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    return Center(
      child: AnimatedSwitcher(
        duration: loginMs(context, 220),
        transitionBuilder: (child, animation) => ClipRect(
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.9), end: Offset.zero)
                .animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOut),
                ),
            child: FadeTransition(opacity: animation, child: child),
          ),
        ),
        child: char.isEmpty
            ? Container(
                key: ValueKey(next ? 'next' : 'empty'),
                width: next ? 3 : 5,
                height: next ? 22 : 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: next
                      ? p.accent
                      : p.textMuted.withValues(alpha: onDark ? 0.8 : 0.4),
                ),
              )
            : FittedBox(
                key: ValueKey('d$char'),
                fit: BoxFit.scaleDown,
                child: Text(
                  char,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: onDark ? p.onAccentDeep : p.text,
                  ),
                ),
              ),
      ),
    );
  }
}
