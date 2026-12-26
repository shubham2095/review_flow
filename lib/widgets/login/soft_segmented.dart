import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'login_palette.dart';
import 'soft_surface.dart';

/// A pill with two or more choices ("Sign in | Join"); the raised knob slides
/// to the chosen one. Needs two or more [labels]. [onChanged] null switches it off.
class SoftSegmented extends StatelessWidget {
  const SoftSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final n = labels.length;
    final enabled = onChanged != null;
    return SizedBox(
      height: 48,
      child: Stack(
        children: [
          const Positioned.fill(child: SoftSurface(inset: true, radius: 24)),
          AnimatedAlign(
            duration: loginMs(context, 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment(-1 + 2 * selected / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: SoftSurface(radius: 20, depth: 0.35),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    enabled: enabled,
                    inMutuallyExclusiveGroup: true,
                    label: labels[i],
                    excludeSemantics: true,
                    onTap: enabled ? () => onChanged!(i) : null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? () => onChanged!(i) : null,
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: loginMs(context, 200),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: i == selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: i == selected ? p.text : p.textMuted,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
