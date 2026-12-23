import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/chatbot_media.dart';
import '../theme/brand.dart';

/// The file a chatbot rule sends back: a "Choose" button, then the chosen file
/// with Change and Remove. Only shows and asks; the screen does the picking and
/// uploading.
class RuleMediaField extends StatelessWidget {
  const RuleMediaField({
    super.key,
    required this.responseType,
    required this.url,
    required this.uploading,
    required this.onPick,
    required this.onClear,
    this.name = '',
  });

  /// image, video or document.
  final String responseType;

  /// The uploaded file's address, empty when none is chosen yet.
  final String url;

  /// The file's name for display; taken from [url] when empty.
  final String name;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback onClear;

  IconData get _icon => switch (responseType) {
    'image' => Icons.image_rounded,
    'video' => Icons.videocam_rounded,
    _ => Icons.insert_drive_file_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final noun = ruleMediaNoun(responseType);
    final kinds = ruleMediaExtensions(
      responseType,
    ).map((e) => e.toUpperCase()).join(', ');
    final help = '$kinds, up to 16 MB.';

    if (uploading) {
      return Semantics(
        liveRegion: true,
        label: 'Uploading the $noun',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: _box(),
          child: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Uploading the $noun...', style: _text(13, ink)),
              ),
            ],
          ),
        ),
      );
    }

    if (url.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: onPick,
            icon: Icon(_icon, size: 20),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            label: Text('Choose a $noun'),
          ),
          const SizedBox(height: 6),
          Text(help, style: _text(11.5, muted)),
        ],
      );
    }

    final shown = name.isEmpty ? ruleMediaNameFromUrl(url) : name;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: _box(),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 52,
              height: 52,
              child: responseType == 'image'
                  ? Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _tile(),
                    )
                  : _tile(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shown,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _text(13, ink, FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text('Sent as a $noun', style: _text(11.5, muted)),
              ],
            ),
          ),
          TextButton(
            onPressed: onPick,
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            child: const Text('Change'),
          ),
          IconButton(
            tooltip: 'Remove the $noun',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _tile() => Container(
    color: brand.withValues(alpha: 0.1),
    child: Icon(_icon, color: brand),
  );

  BoxDecoration _box() =>
      BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16));

  TextStyle _text(double size, Color color, [FontWeight? weight]) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        color: color,
        fontWeight: weight,
        height: 1.35,
      );
}
