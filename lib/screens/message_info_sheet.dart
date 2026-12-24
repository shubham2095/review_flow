import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../theme/brand.dart';
import '../widgets/date_format.dart';
import '../widgets/wa_ui.dart';

/// "Message info": what became of one message. When Meta took it, when it was
/// delivered and read, its type and direction, and Meta's reason when it failed.
class MessageInfoSheet extends StatelessWidget {
  const MessageInfoSheet({super.key, required this.message});

  final WaMessage message;

  /// What to show as "the message": its text, else a word for its kind.
  static String summary(WaMessage m) {
    final text = m.body.trim();
    if (text.isNotEmpty) return text;
    final place = m.location;
    if (place != null) return place.title;
    if (m.attachments.isNotEmpty) {
      final a = m.attachments.first;
      return a.fileName.isEmpty ? '[${a.type}]' : a.fileName;
    }
    return m.type.isEmpty ? 'Message' : '[${m.type}]';
  }

  /// "Read", "Delivered", "Sent", "Failed" and so on, capitalised.
  static String statusLabel(WaMessage m) {
    final s = m.status.trim();
    return s.isEmpty ? 'Unknown' : s[0].toUpperCase() + s.substring(1);
  }

  static String _when(DateTime? d) => d == null ? 'Not yet' : fmtDateTime(d);

  Widget _cell(String label, String value) => Semantics(
    container: true,
    excludeSemantics: true,
    label: '$label: $value',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: muted,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = message;
    final outbound = m.outbound;
    final cells = <Widget>[
      _cell('Status', statusLabel(m)),
      _cell('Direction', outbound ? 'Sent by you' : 'From the customer'),
      if (outbound) ...[
        _cell('Sent', _when(m.sentAt ?? m.createdAt)),
        _cell('Delivered', _when(m.deliveredAt)),
        _cell('Read', _when(m.readAt)),
      ] else
        _cell('Received', _when(m.createdAt)),
      _cell('Type', m.type.isEmpty ? 'text' : m.type),
      if (m.senderName.isNotEmpty) _cell('Sent by', m.senderName),
    ];
    final failed = m.failed || m.errorMessage.trim().isNotEmpty;
    return AppSheet(
      title: 'Message info',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: waBubbleOut.withValues(alpha: outbound ? 0.6 : 0),
              border: outbound ? null : Border.all(color: track),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              summary(m),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13.5,
                height: 1.4,
                color: ink,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 24,
            runSpacing: 14,
            children: [
              for (final c in cells)
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 130,
                    maxWidth: 220,
                  ),
                  child: c,
                ),
            ],
          ),
          if (failed) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: bad.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  [
                    if (m.errorMessage.trim().isNotEmpty)
                      m.errorMessage.trim()
                    else
                      'Meta could not deliver this message.',
                    if (m.errorCode.isNotEmpty) '(Error ${m.errorCode})',
                  ].join(' '),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    height: 1.4,
                    color: bad,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (m.failedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Failed ${fmtDateTime(m.failedAt!)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: muted,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
