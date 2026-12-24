import 'dart:convert';
import 'dart:typed_data';

import 'gbp_models.dart' show asDate, asInt, asMap, asMaps, asStr;

/// The goal of a post, for "Suggest for my business". The keys are the ones
/// the server knows (backend GbpAiService::THEMES, the web's postThemes.ts).
class AiTheme {
  const AiTheme(this.key, this.label);

  /// Empty means "let the AI choose".
  final String key;
  final String label;
}

const kAiThemes = [
  AiTheme('', 'Auto (smart mix)'),
  AiTheme('PROMO', 'Promotion / Offer'),
  AiTheme('NEW', 'New launch'),
  AiTheme('SEASONAL', 'Festival / Seasonal'),
  AiTheme('TESTIMONIAL', 'Testimonial / Trust'),
  AiTheme('SERVICE', 'Service highlight'),
  AiTheme('TIP', 'Tip / Educational'),
  AiTheme('ANNOUNCEMENT', 'Announcement'),
  AiTheme('EVENT', 'Event'),
];

/// POST /ai-media/suggest: an image idea and a post caption written for the
/// business. Free: only making the image costs credits.
class AiSuggestion {
  const AiSuggestion({required this.caption, required this.imagePrompt});

  factory AiSuggestion.fromJson(Map<String, dynamic> j) => AiSuggestion(
    caption: asStr(j['caption']).trim(),
    imagePrompt: asStr(j['image_prompt']).trim(),
  );

  final String caption;
  final String imagePrompt;

  /// The image idea cut to what the "Describe the image" box accepts (1000).
  String get promptForBox => imagePrompt.length <= 1000
      ? imagePrompt
      : imagePrompt.substring(0, 1000).trimRight();

  bool get isEmpty => imagePrompt.isEmpty && caption.isEmpty;
}

/// One image made in AI Studio: GET /ai-media.
class AiMedia {
  const AiMedia({
    required this.id,
    required this.prompt,
    this.imageData = '',
    this.source = '',
    this.createdAt,
  });

  factory AiMedia.fromJson(Map<String, dynamic> j) => AiMedia(
    id: asStr(j['id']),
    prompt: asStr(j['prompt']),
    imageData: asStr(j['image_data']),
    source: asStr(j['source']),
    createdAt: asDate(j['created_at']),
  );

  final String id;
  final String prompt;

  /// The picture as a `data:image/...;base64,` address.
  final String imageData;

  /// `ai` for a real image, `fallback` for the grey placeholder the server
  /// saves when the image AI could not make one.
  final String source;
  final DateTime? createdAt;

  /// True when this is a real picture the phone can show and share.
  bool get hasImage => aiMediaBytes(imageData) != null;
}

/// What POST /ai-media returns.
class AiMediaResult {
  const AiMediaResult({
    required this.media,
    required this.madeImage,
    this.branded = false,
    this.reason = '',
    this.credits,
  });

  factory AiMediaResult.fromJson(Map<String, dynamic> j) {
    final source = asStr(j['source']);
    return AiMediaResult(
      media: AiMedia.fromJson(asMap(j['media'])),
      // A "branded" graphic is a real picture too, and it is charged.
      madeImage: source == 'ai' || source == 'branded',
      branded: source == 'branded',
      reason: asStr(j['reason']),
      credits: j['credits'] == null ? null : asInt(j['credits']),
    );
  }

  final AiMedia media;

  /// False when only a placeholder was saved (and no credits were used).
  final bool madeImage;

  /// True when the AI photo models were not available and the server drew a
  /// branded graphic for the business instead.
  final bool branded;

  /// Why the AI photo model was not used (empty when it was).
  final String reason;

  /// Credits left after this, when the server says.
  final int? credits;
}

List<AiMedia> aiMediaList(Map<String, dynamic> res) =>
    asMaps(res['media']).map(AiMedia.fromJson).toList();

/// The picture bytes of a base64 `data:` address. Null when it is not an
/// image the phone can draw (empty, not base64, or SVG: the server's
/// placeholder is an SVG).
Uint8List? aiMediaBytes(String dataUri) {
  if (!dataUri.startsWith('data:image/')) return null;
  final comma = dataUri.indexOf(',');
  if (comma < 0) return null;
  final head = dataUri.substring(0, comma).toLowerCase();
  if (!head.contains(';base64') || head.contains('svg')) return null;
  try {
    final bytes = base64Decode(dataUri.substring(comma + 1));
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

/// `png`, `jpg` or `webp`, judged from the first bytes; `png` when unsure.
String aiMediaExtension(List<int> bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) return 'jpg';
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'webp';
  }
  return 'png';
}
