import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/access_problem.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// "Find hot leads": asks the AI to look through recent chats for customers
/// ready to buy. The server works in the background, so after a scan the list
/// is reloaded a few seconds later ([onScanned]) and again by pulling down.
class HotScanBar extends StatefulWidget {
  const HotScanBar({
    super.key,
    required this.onScanned,
    this.scan,
    this.reloadAfter = const Duration(seconds: 8),
  });

  /// Called a little after a scan was accepted, to reload the list.
  final VoidCallback onScanned;

  /// The server call; replaceable in tests.
  final Future<String> Function()? scan;
  final Duration reloadAfter;

  @override
  State<HotScanBar> createState() => _HotScanBarState();
}

class _HotScanBarState extends State<HotScanBar> {
  bool _busy = false;

  /// Right after a scan the button rests, so the AI is not asked again at once.
  bool _resting = false;
  Timer? _reload;
  Timer? _rest;

  @override
  void dispose() {
    _reload?.cancel();
    _rest?.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy || _resting) return;
    setState(() => _busy = true);
    try {
      final message = await (widget.scan ?? WhatsAppService.scanHotLeads)();
      if (!mounted) return;
      showToast(context, message);
      setState(() {
        _busy = false;
        _resting = true;
      });
      _reload?.cancel();
      _reload = Timer(widget.reloadAfter, () {
        if (mounted) widget.onScanned();
      });
      _rest?.cancel();
      _rest = Timer(const Duration(seconds: 30), () {
        if (mounted) setState(() => _resting = false);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, errorLine(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final off = _busy || _resting;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: bad.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: bad.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_fire_department_rounded, color: bad, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'The AI can look through your recent chats for customers who '
              'are ready to buy.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                height: 1.35,
                color: ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: off ? null : _run,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              foregroundColor: bad,
            ),
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _resting ? 'Scanning' : 'Scan chats',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
