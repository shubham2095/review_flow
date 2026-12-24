import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/access_problem.dart';
import '../services/qr_share.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// "Get more reviews": the review link (editable), share buttons and a QR code.
/// Everything is built from what is typed right now, so it works at once after
/// editing the link, before it is saved.
class ReviewShareCard extends StatefulWidget {
  const ReviewShareCard({
    super.key,
    required this.controller,
    required this.businessName,
    required this.onMessage,
    this.errorText,
    this.openLink,
    this.shareQr,
  });

  final TextEditingController controller;

  /// Shown in the share message ("Please leave the name a quick review").
  final String Function() businessName;
  final ValueChanged<String> onMessage;
  final String? errorText;

  /// Test hooks.
  final Future<bool> Function(Uri)? openLink;
  final Future<void> Function(String)? shareQr;

  @override
  State<ReviewShareCard> createState() => _ReviewShareCardState();
}

class _ReviewShareCardState extends State<ReviewShareCard> {
  bool _preparing = false;

  /// Only a real web link can be shared or turned into a QR code.
  String? get _link {
    final v = widget.controller.text.trim();
    final uri = Uri.tryParse(v);
    final ok =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.contains('.') &&
        !v.contains(' ');
    return ok ? v : null;
  }

  Future<void> _open(Uri uri) async {
    try {
      final ok = widget.openLink != null
          ? await widget.openLink!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) widget.onMessage('No app found to open this.');
    } catch (_) {
      widget.onMessage('No app found to open this.');
    }
  }

  Future<void> _shareQr(String link) async {
    if (_preparing) return;
    setState(() => _preparing = true);
    try {
      await (widget.shareQr ?? shareQrImage)(link);
    } catch (e) {
      widget.onMessage(errorLine(e));
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final link = _link;
          final shares = link == null
              ? null
              : reviewShareLinks(link, widget.businessName());
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Get more reviews',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Give customers a link to review you on Google. Reviews build trust and help you stand out on Search and Maps.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: muted,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: widget.controller,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: waInputDecoration(
                  'Review link',
                  hint: 'https://g.page/r/.../review',
                  helper:
                      'Paste your Google "Get more reviews" link (g.page/r/.../review).',
                  onWhite: true,
                ).copyWith(errorText: widget.errorText),
              ),
              const SizedBox(height: 10),
              if (link == null)
                Text(
                  widget.controller.text.trim().isEmpty
                      ? 'Add your review link to share it and get a QR code.'
                      : 'Enter a valid link to share it and get a QR code.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: muted,
                  ),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: link));
                        HapticFeedback.selectionClick();
                        widget.onMessage('Review link copied');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(shares!.whatsapp),
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('WhatsApp'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(shares!.email),
                      icon: const Icon(Icons.email_outlined, size: 18),
                      label: const Text('Email'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(shares!.facebook),
                      icon: const Icon(Icons.facebook_rounded, size: 18),
                      label: const Text('Facebook'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: Semantics(
                    label: 'QR code for your review link',
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE6EAF2)),
                      ),
                      child: QrImageView(data: link, size: 160),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: FilledButton.tonalIcon(
                    onPressed: _preparing ? null : () => _shareQr(link),
                    icon: _preparing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: const Text('Share QR code'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
