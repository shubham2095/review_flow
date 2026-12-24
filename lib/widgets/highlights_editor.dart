import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/brand.dart';
import 'wa_ui.dart';

/// One add/remove list of short items (a highlight group such as "Parking").
class HighlightsEditor extends StatefulWidget {
  const HighlightsEditor({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final List<String> items;
  final ValueChanged<List<String>> onChanged;

  @override
  State<HighlightsEditor> createState() => _HighlightsEditorState();
}

class _HighlightsEditorState extends State<HighlightsEditor> {
  final _draft = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _add() {
    final v = _draft.text.trim();
    if (v.isEmpty) return;
    if (widget.items.any((e) => e.toLowerCase() == v.toLowerCase())) {
      _draft.clear();
      return;
    }
    widget.onChanged([...widget.items, v]);
    _draft.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _draft,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _add(),
                  decoration: waInputDecoration(
                    'Add a ${widget.label.toLowerCase()} highlight',
                    onWhite: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Add to ${widget.label}',
                onPressed: _add,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          if (widget.items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final it in widget.items)
                  InputChip(
                    label: Text(it),
                    onDeleted: () => widget.onChanged([
                      for (final x in widget.items)
                        if (x != it) x,
                    ]),
                    deleteButtonTooltipMessage: 'Remove $it',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
