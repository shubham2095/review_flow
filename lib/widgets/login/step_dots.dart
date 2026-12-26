import 'package:flutter/material.dart';

import 'login_palette.dart';

/// "Step 2 of 3" as dots: the current one is long and gold.
class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.count, required this.index});

  final int count;

  /// The step now, from 0.
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    return Semantics(
      label: 'Step ${index + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: loginMs(context, 280),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 22 : 6,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: i == index
                    ? p.accent
                    : i < index
                    ? p.accent.withValues(alpha: 0.5)
                    : p.textMuted.withValues(alpha: 0.35),
              ),
            ),
        ],
      ),
    );
  }
}
