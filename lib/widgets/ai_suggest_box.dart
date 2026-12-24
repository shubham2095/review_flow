import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ai_media_models.dart';
import '../services/access_problem.dart';
import '../services/ai_media_service.dart';
import '../services/location_store.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// "Not sure what to make?": the AI writes an image idea and a post caption for
/// this business. The idea goes into [prompt] (the "Describe the image" box);
/// the caption is shown to copy or share. Free: only making the image costs
/// credits.
class AiSuggestBox extends StatefulWidget {
  const AiSuggestBox({
    super.key,
    required this.prompt,
    this.enabled = true,
    this.suggest,
    this.locationId,
    this.onCaption,
  });

  /// The "Describe the image" box this fills.
  final TextEditingController prompt;
  final bool enabled;

  /// The server call; replaceable in tests.
  final Future<AiSuggestion> Function(String theme)? suggest;

  /// The location to suggest for; the one chosen in the top bar by default.
  final String? Function()? locationId;

  /// Told the caption each time a suggestion arrives, so it can be used when
  /// the image is posted.
  final ValueChanged<String>? onCaption;

  @override
  State<AiSuggestBox> createState() => _AiSuggestBoxState();
}

class _AiSuggestBoxState extends State<AiSuggestBox> {
  String _theme = '';
  bool _busy = false;
  String? _problem;
  String _caption = '';

  Future<AiSuggestion> _call(String theme) => AiMediaService.suggest(
    theme: theme,
    locationId: widget.locationId != null
        ? widget.locationId!()
        : LocationStore.selectedId.value,
  );

  Future<void> _run() async {
    if (_busy) return;
    final typed = widget.prompt.text.trim();
    if (typed.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace what you wrote?'),
          content: const Text(
            'The suggested image idea goes into the description box in place '
            'of your text.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep mine'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final s = await (widget.suggest ?? _call)(_theme);
      if (!mounted) return;
      if (s.isEmpty) {
        setState(() {
          _busy = false;
          _problem = 'The AI had no idea this time. Please try again.';
        });
        return;
      }
      if (s.imagePrompt.isNotEmpty) widget.prompt.text = s.promptForBox;
      setState(() {
        _busy = false;
        _caption = s.caption;
      });
      widget.onCaption?.call(s.caption);
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _busy = false;
        _problem = errorLine(e);
      });
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _caption));
    if (mounted) showToast(context, 'Caption copied.');
  }

  Future<void> _share(BuildContext buttonContext) async {
    // iPad needs to know where the share sheet should point from.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(text: _caption, sharePositionOrigin: origin),
      );
    } catch (_) {
      if (mounted) showToast(context, 'Could not open sharing.');
    }
  }

  TextStyle _text(double size, {FontWeight? weight, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? muted,
        height: 1.4,
      );

  @override
  Widget build(BuildContext context) {
    final off = !widget.enabled || _busy;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: brand.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                color: brand,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Not sure what to make?',
                    style: _text(14, weight: FontWeight.w800, color: ink),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pick a goal and the AI suggests an image idea and a caption for '
            'your business. Free: only creating the image uses credits.',
            style: _text(12),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _theme,
            isExpanded: true,
            decoration: waInputDecoration('Goal of the post', onWhite: false),
            items: [
              for (final t in kAiThemes)
                DropdownMenuItem(value: t.key, child: Text(t.label)),
            ],
            onChanged: off ? null : (v) => setState(() => _theme = v ?? ''),
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: off ? null : _run,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text(_busy ? 'Thinking...' : 'Suggest for my business'),
          ),
          if (_problem != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(_problem!, style: _text(12.5, color: bad)),
            ),
          ],
          if (_caption.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Suggested caption',
                    style: _text(12, weight: FontWeight.w800, color: muted),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(_caption, style: _text(13.5, color: ink)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _copy,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copy'),
                      ),
                      Builder(
                        builder: (ctx) => TextButton.icon(
                          onPressed: () => _share(ctx),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 44),
                          ),
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: const Text('Share'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The image idea is in the box below. Change it if you like, then '
              'create the image.',
              style: _text(11.5),
            ),
          ],
        ],
      ),
    );
  }
}
