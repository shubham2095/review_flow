/// Phone numbers found anywhere in the text of a CSV or TXT file, as the web
/// app does it: every run of digits (with spaces, dashes or brackets between
/// them) that is at least 10 digits long counts, whatever column it is in. A
/// header line is skipped by itself because it has no digits.
List<String> numbersFromFileText(String text) {
  final found = <String>[];
  final seen = <String>{};
  for (final m in RegExp(r'\+?\d[\d \t\-()]{8,}\d').allMatches(text)) {
    final raw = m.group(0)!;
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 15) continue;
    if (seen.add(digits)) found.add(digits);
  }
  return found;
}

/// Adds [found] to the text already typed (one number per line), leaving out
/// numbers already there. Returns the new text and how many were new.
({String text, int added}) mergeNumbers(
  String existingText,
  List<String> found,
) {
  final have = <String>{};
  final lines = <String>[];
  for (final raw in existingText.split(RegExp(r'[\n,;]'))) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    lines.add(t);
    have.add(t.replaceAll(RegExp(r'\D'), ''));
  }
  var added = 0;
  for (final n in found) {
    if (have.add(n)) {
      lines.add(n);
      added++;
    }
  }
  return (text: lines.join('\n'), added: added);
}
