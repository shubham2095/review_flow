import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import 'wa_ui.dart';

/// Asks which tags a campaign should go to. Returns the chosen tag names (the
/// server matches the audience by tag name), or null when closed without
/// pressing Done.
Future<List<String>?> pickCampaignTags(
  BuildContext context, {
  required List<String> selected,
  Future<List<WaTag>> Function()? loadTags,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => CampaignTagPicker(selected: selected, loadTags: loadTags),
  );
}

class CampaignTagPicker extends StatefulWidget {
  const CampaignTagPicker({super.key, required this.selected, this.loadTags});

  final List<String> selected;
  final Future<List<WaTag>> Function()? loadTags;

  @override
  State<CampaignTagPicker> createState() => _CampaignTagPickerState();
}

class _CampaignTagPickerState extends State<CampaignTagPicker> {
  final _typed = TextEditingController();
  late final List<String> _chosen = [...widget.selected];
  List<String> _known = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final tags = await (widget.loadTags ?? WhatsAppService.tags)();
      if (!mounted) return;
      setState(() {
        _known = [for (final t in tags) t.name];
        _loading = false;
      });
    } catch (_) {
      // The list is a help; a tag can still be typed.
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _has(String tag) =>
      _chosen.any((t) => t.toLowerCase() == tag.toLowerCase());

  void _toggle(String tag) {
    setState(() {
      if (_has(tag)) {
        _chosen.removeWhere((t) => t.toLowerCase() == tag.toLowerCase());
      } else {
        _chosen.add(tag);
      }
    });
  }

  void _addTyped() {
    final tag = _typed.text.replaceAll(RegExp(r'[,;|]'), ' ').trim();
    if (tag.isEmpty) return;
    setState(() {
      if (!_has(tag)) _chosen.add(tag);
      _typed.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Tags typed here that are not on the account's list yet.
    final extra = [
      for (final t in _chosen)
        if (!_known.any((k) => k.toLowerCase() == t.toLowerCase())) t,
    ];
    return AppSheet(
      title: 'Choose tags',
      subtitle:
          'The campaign goes to people who have any of these tags. Use the '
          'tag exactly as it is written on the contact.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_known.isEmpty && extra.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'No saved tags yet. Type a tag you used on a contact below.',
                style: GoogleFonts.plusJakartaSans(fontSize: 13, color: muted),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final t in [..._known, ...extra])
                  FilterChip(
                    label: Text(t),
                    selected: _has(t),
                    onSelected: (_) => _toggle(t),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _typed,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addTyped(),
            decoration: waInputDecoration('Or type a tag').copyWith(
              suffixIcon: IconButton(
                tooltip: 'Add tag',
                icon: const Icon(Icons.add_circle_rounded, color: brand),
                onPressed: _addTyped,
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () {
              _addTyped();
              Navigator.of(context).pop(_chosen);
            },
            child: Text(
              _chosen.isEmpty ? 'Done (everyone)' : 'Done (${_chosen.length})',
            ),
          ),
        ],
      ),
    );
  }
}
