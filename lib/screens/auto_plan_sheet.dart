import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/ai_media_models.dart';
import '../services/api_service.dart';
import '../services/gbp_service.dart';
import '../theme/brand.dart';
import '../widgets/sheet_notice.dart';
import '../widgets/wa_ui.dart';

/// Asks the AI for a batch of scheduled Google posts. Pops with the server's
/// confirmation message when the plan was created.
class AutoPlanSheet extends StatefulWidget {
  const AutoPlanSheet({super.key, required this.locationId, this.plan});

  final String? locationId;

  /// The server call; replaceable in tests.
  final Future<({int created, String message, int credits})> Function({
    String? locationId,
    required int count,
    required int cadenceDays,
    required bool withImages,
    String? theme,
  })?
  plan;

  @override
  State<AutoPlanSheet> createState() => _AutoPlanSheetState();
}

class _AutoPlanSheetState extends State<AutoPlanSheet> {
  double _count = 4;
  double _cadence = 3;
  bool _withImages = false;

  /// The goal of the posts (a key from kAiThemes); empty = a smart mix.
  String _theme = '';
  bool _busy = false;

  // Shown inside the sheet: a snack bar would sit behind it and go unseen.
  String? _notice;

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final res = await (widget.plan ?? GbpService.autoPlan)(
        locationId: widget.locationId,
        count: _count.round(),
        cadenceDays: _cadence.round(),
        withImages: _withImages,
        theme: _theme,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        res.message.isNotEmpty
            ? res.message
            : '${res.created} posts scheduled.',
      );
    } catch (e) {
      if (!mounted) return;
      final err = friendlyException(e);
      HapticFeedback.lightImpact();
      // The app never sells credits: an empty balance is just a message.
      setState(() {
        _busy = false;
        _notice = err.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: muted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'AI content plan',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'The AI writes a batch of varied posts for your business and '
              'schedules them for you. Posts go live on their date.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Number of posts: ${_count.round()}',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Slider(
              value: _count,
              min: 1,
              max: 8,
              divisions: 7,
              label: '${_count.round()}',
              onChanged: _busy ? null : (v) => setState(() => _count = v),
            ),
            DropdownButtonFormField<String>(
              initialValue: _theme,
              isExpanded: true,
              decoration: waInputDecoration('Post type / goal', onWhite: false),
              items: [
                for (final t in kAiThemes)
                  DropdownMenuItem(value: t.key, child: Text(t.label)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _theme = v ?? ''),
            ),
            const SizedBox(height: 14),
            Text(
              'One post every ${_cadence.round()} ${_cadence.round() == 1 ? 'day' : 'days'}',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Slider(
              value: _cadence,
              min: 1,
              max: 14,
              divisions: 13,
              label: '${_cadence.round()}',
              onChanged: _busy ? null : (v) => setState(() => _cadence = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Create an AI image for each post'),
              subtitle: const Text('Uses extra credits and takes longer'),
              value: _withImages,
              onChanged: _busy ? null : (v) => setState(() => _withImages = v),
            ),
            const SizedBox(height: 4),
            // What the settings above add up to, in plain words.
            Text(
              '${_count.round()} ${_count.round() == 1 ? 'post' : 'posts'} over '
              '${(_count.round() * _cadence.round())} days, starting soon.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 12),
            SheetNotice(_notice),
            FilledButton.icon(
              onPressed: _busy ? null : _generate,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(_busy ? 'Creating your plan...' : 'Generate plan'),
            ),
          ],
        ),
      ),
    );
  }
}
