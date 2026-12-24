import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/gbp_models.dart';
import '../theme/brand.dart';

/// Review trends over the last months (the web's three charts): the average
/// rating, how many reviews came in by stars, and how fast they were answered.
class ReviewTrendsCard extends StatelessWidget {
  const ReviewTrendsCard({
    super.key,
    required this.trends,
    required this.averageRating,
  });

  final ReviewTrends trends;
  final double averageRating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Review trends',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: ink,
            ),
          ),
          Text(
            'Month by month',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 14),
          _Heading(
            title: 'Average rating',
            big: averageRating.toStringAsFixed(1),
            unit: 'now',
          ),
          Semantics(
            label:
                'Average rating by month: ${trends.describe(trends.avgRating, 'out of 5')}',
            child: SizedBox(
              height: 120,
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  labels: trends.labels,
                  values: trends.avgRating,
                  color: royalViolet,
                  top: 5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _Heading(
            title: 'Reviews by stars',
            big: '${trends.totalReviews}',
            unit: trends.totalReviews == 1 ? 'review' : 'reviews',
          ),
          Semantics(
            label: 'Reviews each month: ${trends.countsText}',
            child: SizedBox(
              height: 120,
              child: CustomPaint(
                size: Size.infinite,
                painter: _StackedPainter(trends),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              for (final s in [5, 4, 3, 2, 1])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: starColors[s],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$s star',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: muted,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          _Heading(
            title: 'Time to reply',
            big: trends.avgResponseDays > 0
                ? trends.avgResponseDays.toStringAsFixed(1)
                : '-',
            unit: 'days on average',
          ),
          Semantics(
            label:
                'Days to reply by month: ${trends.describe(trends.responseDays, 'days')}',
            child: SizedBox(
              height: 120,
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  labels: trends.labels,
                  values: trends.responseDays,
                  color: brand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Star colours, 1 to 5, as on the web.
const starColors = {
  1: Color(0xFFEF4444),
  2: Color(0xFFF97316),
  3: Color(0xFFF59E0B),
  4: Color(0xFF84CC16),
  5: Color(0xFF22C55E),
};

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.big, required this.unit});

  final String title;
  final String big;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 6,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: ink,
            ),
          ),
          Text(
            big,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: ink,
            ),
          ),
          Text(
            unit,
            style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
          ),
        ],
      ),
    );
  }
}

void _label(Canvas canvas, String text, Offset center, double width) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(fontSize: 9, color: muted),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: width);
  tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy));
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.labels,
    required this.values,
    required this.color,
    this.top,
  });

  final List<String> labels;
  final List<double?> values;
  final Color color;

  /// The top of the scale; null = the biggest value.
  final double? top;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 14.0;
    const padTop = 8.0;
    const padBottom = 18.0;
    final n = values.length;
    if (n == 0) return;
    final hi =
        top ?? values.fold<double>(1, (m, v) => v != null && v > m ? v : m);
    final w = size.width - padX * 2;
    final h = size.height - padTop - padBottom;
    double px(int i) => padX + (n == 1 ? w / 2 : i / (n - 1) * w);
    double py(double v) => padTop + h - (v / hi).clamp(0.0, 1.0) * h;

    final grid = Paint()
      ..color = const Color(0xFFE6EAF2)
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = padTop + f * h;
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), grid);
    }

    final pts = <Offset>[
      for (var i = 0; i < n; i++)
        if (values[i] != null) Offset(px(i), py(values[i]!)),
    ];
    if (pts.length > 1) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final p in pts) {
      canvas.drawCircle(p, 3, Paint()..color = color);
    }
    final every = n > 6 ? 2 : 1;
    for (var i = 0; i < n && i < labels.length; i += every) {
      _label(canvas, labels[i], Offset(px(i), size.height - 14), 40);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values || old.color != color || old.labels != labels;
}

class _StackedPainter extends CustomPainter {
  _StackedPainter(this.trends);

  final ReviewTrends trends;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 8.0;
    const padBottom = 18.0;
    final n = trends.labels.length;
    if (n == 0) return;
    final h = size.height - padBottom - 4;
    final hi = trends.maxMonthly.toDouble().clamp(1.0, double.infinity);
    final slot = (size.width - padX * 2) / n;
    final bar = slot * 0.62;
    for (var i = 0; i < n; i++) {
      final x = padX + slot * i + (slot - bar) / 2;
      var y = 4 + h;
      for (final s in [1, 2, 3, 4, 5]) {
        final v = i < (trends.breakdown[s]?.length ?? 0)
            ? trends.breakdown[s]![i]
            : 0;
        if (v <= 0) continue;
        final bh = (v / hi * h).clamp(2.0, h);
        y -= bh;
        canvas.drawRect(
          Rect.fromLTWH(x, y, bar, bh),
          Paint()..color = starColors[s]!,
        );
      }
      _label(
        canvas,
        trends.labels[i],
        Offset(padX + slot * i + slot / 2, size.height - 14),
        slot + 8,
      );
    }
  }

  @override
  bool shouldRepaint(_StackedPainter old) => old.trends != trends;
}
