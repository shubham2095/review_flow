// Rules for the file a chatbot rule sends back: which files WhatsApp accepts
// for each kind of reply, and how big. The server accepts jpg, jpeg, png,
// webp, gif, mp4, 3gp, pdf, doc, docx, xls, xlsx, ppt and pptx, up to 16 MB.

/// The most the server takes (WhatsApp's own limit for media).
const kRuleMediaMaxBytes = 16 * 1024 * 1024;

/// Reply kinds that send a file.
const kRuleMediaTypes = ['image', 'video', 'document'];

bool isRuleMediaType(String responseType) =>
    kRuleMediaTypes.contains(responseType);

const _extensions = {
  'image': ['jpg', 'jpeg', 'png', 'webp'],
  'video': ['mp4', '3gp'],
  'document': ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'],
};

/// The file endings that fit [responseType], for a file picker.
List<String> ruleMediaExtensions(String responseType) =>
    _extensions[responseType] ?? const [];

/// "photo", "video" or "document", for sentences.
String ruleMediaNoun(String responseType) => switch (responseType) {
  'image' => 'photo',
  'video' => 'video',
  'document' => 'document',
  _ => 'file',
};

String _extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 || dot == name.length - 1
      ? ''
      : name.substring(dot + 1).toLowerCase();
}

/// A photo picked from the gallery or camera is re-encoded as JPEG by the
/// picker, but on iPhone its name can still end in .heic. Give it a name the
/// server accepts: keep jpg, jpeg, png and webp, otherwise use .jpg.
String ruleImageFileName(String name) {
  final clean = name.trim().isEmpty ? 'photo' : name.trim();
  final ext = _extensionOf(clean);
  if (_extensions['image']!.contains(ext)) return clean;
  final dot = clean.lastIndexOf('.');
  final base = dot <= 0 ? clean : clean.substring(0, dot);
  return '$base.jpg';
}

/// Why this file cannot be sent for [responseType], in a sentence for the
/// person, or null when it can.
String? ruleMediaProblem(String responseType, String filename, int bytes) {
  final noun = ruleMediaNoun(responseType);
  if (bytes <= 0) return 'That file is empty. Choose another $noun.';
  if (bytes > kRuleMediaMaxBytes) {
    return 'That $noun is over 16 MB. Choose a smaller one.';
  }
  final allowed = ruleMediaExtensions(responseType);
  if (!allowed.contains(_extensionOf(filename))) {
    final list = allowed.map((e) => e.toUpperCase()).join(', ');
    return 'WhatsApp can send these as a $noun: $list.';
  }
  return null;
}

/// The file's name from its address: ".../2026/12/menu%20card.pdf" gives
/// "menu card.pdf".
String ruleMediaNameFromUrl(String url) {
  final uri = Uri.tryParse(url);
  final last = (uri == null || uri.pathSegments.isEmpty)
      ? ''
      : uri.pathSegments.last;
  return last.isEmpty ? 'File' : Uri.decodeComponent(last);
}
