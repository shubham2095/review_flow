import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../services/access_problem.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';

/// "WhatsApp account, live from Meta": daily messaging limit, quality rating,
/// account standing and balance. Best effort: if Meta cannot be reached the
/// card says so and the rest of the page is not affected.
class WaAccountHealthCard extends StatefulWidget {
  const WaAccountHealthCard({super.key, this.load});

  /// Replaces the server call (tests).
  final Future<WaAccountHealth> Function()? load;

  @override
  State<WaAccountHealthCard> createState() => _WaAccountHealthCardState();
}

class _WaAccountHealthCardState extends State<WaAccountHealthCard> {
  WaAccountHealth? _health;
  Object? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    final gen = ++_generation;
    setState(() => _loading = true);
    try {
      final h = await (widget.load ?? WhatsAppService.accountHealth)();
      if (!mounted || gen != _generation) return;
      setState(() {
        _health = h;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Color _qualityColor(String rating) => switch (rating.toUpperCase()) {
    'GREEN' => good,
    'YELLOW' => warn,
    'RED' => bad,
    _ => ink,
  };

  String _qualityHint(String rating) => switch (rating.toUpperCase()) {
    'GREEN' => 'Meta rates this number High. Keep it up.',
    'YELLOW' => 'Medium. Fewer blocks and reports will improve it.',
    'RED' => 'Low. Meta may reduce how many people you can message.',
    '' => 'Meta rates this from your delivery and block rate.',
    _ =>
      'Meta has not rated this number yet. New numbers are rated after a few '
          'days of sending.',
  };

  @override
  Widget build(BuildContext context) {
    final h = _health;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'WhatsApp account, live from Meta',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      tooltip: 'Refresh account status',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _fetch,
                    ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(right: 8), child: _content(h)),
        ],
      ),
    );
  }

  Widget _content(WaAccountHealth? h) {
    if (h == null) {
      if (_loading) {
        return _note('Fetching live status from Meta…');
      }
      return _note(
        _error == null
            ? 'Live status is not available yet.'
            : errorLine(_error!),
        color: bad,
      );
    }
    if (!h.hasHealth) {
      return _note(
        h.error.isNotEmpty
            ? h.error
            : 'Live status is not available yet. Open your number, tap Sync, '
                  'then refresh.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Tile(
                label: 'Daily messaging limit',
                value: h.limitText,
                hint: 'New people you can start a chat with each day',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Tile(
                label: 'Quality rating',
                value: waQualityLabel(h.quality),
                color: _qualityColor(h.quality),
                hint: _qualityHint(h.quality),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Tile(
                label: 'Account status',
                value: h.statusText,
                hint: [
                  if (h.displayNumber.isNotEmpty) h.displayNumber,
                  if (h.billingCurrency.isNotEmpty)
                    'billed in ${h.billingCurrency}',
                ].join(' · '),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Tile(
                label: 'Account balance',
                value: h.balanceText,
                hint: h.balanceAmount.isEmpty
                    ? 'No prepaid balance. Billed per conversation.'
                    : 'Credit line left, live from Meta',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'WhatsApp charges per 24-hour conversation. Your charges are in '
          'Meta Business Manager, under WhatsApp Manager.',
          style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
        ),
      ],
    );
  }

  Widget _note(String text, {Color color = muted}) => Padding(
    padding: const EdgeInsets.only(top: 2, bottom: 6),
    child: Text(
      text,
      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: color),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    this.hint = '',
    this.color = ink,
  });

  final String label;
  final String value;
  final String hint;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label: $value. $hint',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                hint,
                style: GoogleFonts.plusJakartaSans(fontSize: 11, color: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
