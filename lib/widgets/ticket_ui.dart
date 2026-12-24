import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/brand.dart';

/// How urgent a ticket is, in the order the web offers them.
const kTicketPriorities = ['low', 'medium', 'high', 'urgent'];

const kTicketStatuses = ['open', 'in_progress', 'resolved', 'closed'];

const kTicketCategories = {
  'billing': ('Billing', Icons.receipt_long_rounded),
  'technical': ('Technical', Icons.build_rounded),
  'account': ('Account', Icons.person_rounded),
  'other': ('Other', Icons.help_outline_rounded),
};

String ticketPriorityLabel(String p) =>
    p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1);

String ticketStatusLabel(String s) {
  final w = s.replaceAll('_', ' ');
  return w.isEmpty ? '' : w[0].toUpperCase() + w.substring(1);
}

Color ticketPriorityColor(String p) {
  switch (p) {
    case 'urgent':
      return bad;
    case 'high':
      return warn;
    case 'medium':
      return brand;
    default:
      return muted;
  }
}

/// A small coloured pill with the ticket's priority.
class PriorityChip extends StatelessWidget {
  const PriorityChip(this.priority, {super.key});

  final String priority;

  @override
  Widget build(BuildContext context) {
    if (priority.isEmpty) return const SizedBox.shrink();
    final color = ticketPriorityColor(priority);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '${priority.toUpperCase()} PRIORITY',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

/// The "Load more" button under a paged list: shows how much is on screen.
class LoadMoreButton extends StatelessWidget {
  const LoadMoreButton({
    super.key,
    required this.shown,
    required this.total,
    required this.busy,
    required this.onPressed,
  });

  final int shown;
  final int total;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Center(
        child: busy
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              )
            : OutlinedButton(
                onPressed: onPressed,
                child: Text('Load more  ·  $shown of $total'),
              ),
      ),
    );
  }
}
