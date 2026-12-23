import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/access_problem.dart';
import '../services/nav_access.dart';
import '../services/session.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// What the AI found about a hot lead: the score out of 100, why, and a button
/// to take them off the Hot List (the contact is kept). Shown in the chat's
/// contact card and in the contact sheet.
class HotLeadCard extends StatefulWidget {
  const HotLeadCard({
    super.key,
    required this.contactId,
    required this.reason,
    required this.onRemoved,
    this.score,
    this.unhot,
    this.name = '',
  });

  final String contactId;
  final String name;
  final int? score;
  final String reason;

  /// Called once the server has taken the mark off.
  final VoidCallback onRemoved;

  /// The server call; replaceable in tests.
  final Future<void> Function(String id)? unhot;

  @override
  State<HotLeadCard> createState() => _HotLeadCardState();
}

class _HotLeadCardState extends State<HotLeadCard> {
  bool _busy = false;

  Future<void> _remove() async {
    final who = widget.name.trim().isEmpty
        ? 'This contact'
        : widget.name.trim();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove from the Hot List?'),
        content: Text(
          '$who stays in your contacts. The AI may mark them hot again if '
          'they show interest later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final call =
          widget.unhot ??
          (String id) async {
            await WhatsAppService.unhotContact(id);
          };
      await call(widget.contactId);
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onRemoved();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, errorLine(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    final canRemove = navAllowed(
      Session.current,
      const NavRule(perm: 'contacts.update'),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: bad.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: bad,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Hot lead',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: ink,
                  ),
                ),
              ),
              if (score != null)
                Semantics(
                  label: 'Score $score out of 100',
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: bad,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Score $score',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (widget.reason.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              widget.reason.trim(),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: ink,
                height: 1.4,
              ),
            ),
          ],
          if (canRemove)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _remove,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  foregroundColor: bad,
                  padding: const EdgeInsets.only(left: 0, right: 8),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.close_rounded, size: 18),
                label: Text(
                  'Remove from Hot List',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
