import 'contact_import.dart' show detectDelimiter, splitCsvLine;

/// A header cell that names the phone column.
final _phoneHeader = RegExp(
  r'phone|mobile|whatsapp|\bmob\b|\bcell\b|\btel\b|contact (no|number)',
  caseSensitive: false,
);

/// A cell that is only a phone number: digits with spaces, dashes or
/// brackets between them. A date, a time or an order id has other characters
/// and is left out.
final _phoneCell = RegExp(r'^\+?[\d ()\-]+$');

String _cleanCell(String c) {
  var t = c.trim();
  if (t.length >= 2 &&
      (t.startsWith('"') || t.startsWith("'")) &&
      t.endsWith(t[0])) {
    t = t.substring(1, t.length - 1).trim();
  }
  // A spreadsheet can save a number as 9876543210.0
  return t.replaceFirst(RegExp(r'\.0+$'), '');
}

/// Phone numbers in the text of a CSV or TXT file. The file is read cell by
/// cell (a cell ends at a comma, semicolon, tab or line end; a quoted cell may
/// hold those, as in "Sharma, Rahul"), so a number never runs into the cell
/// next to it. When the first line names a phone column ("phone", "mobile",
/// ...) only that column is read, unless it holds no number at all (a column
/// like "WhatsApp opt-in"): then every cell is checked. Without such a header
/// every cell that is only a number counts. Numbers must be 10 to 15 digits.
List<String> numbersFromFileText(String text) {
  final rows = [
    for (final line in text.split(RegExp(r'\r\n|\r|\n')))
      if (line.trim().isNotEmpty)
        [
          for (final c in splitCsvLine(line, detectDelimiter(line)))
            _cleanCell(c),
        ],
  ];
  if (rows.isEmpty) return [];
  var column = -1;
  var start = 0;
  final head = rows.first;
  if (!head.any((c) => RegExp(r'\d{10}').hasMatch(c))) {
    column = head.indexWhere(_phoneHeader.hasMatch);
    if (column >= 0) start = 1;
  }
  List<String> scan(int onlyColumn) {
    final found = <String>[];
    final seen = <String>{};
    for (final row in rows.skip(start)) {
      final cells = onlyColumn < 0
          ? row
          : (onlyColumn < row.length ? [row[onlyColumn]] : <String>[]);
      for (final cell in cells) {
        if (!_phoneCell.hasMatch(cell)) continue;
        final digits = cell.replaceAll(RegExp(r'\D'), '');
        if (digits.length < 10 || digits.length > 15) continue;
        if (seen.add(digits)) found.add(digits);
      }
    }
    return found;
  }

  final found = scan(column);
  // The header named a column that holds no number (the first match was
  // "WhatsApp opt-in", the numbers are under "Phone"): look at every cell.
  if (found.isEmpty && column >= 0) return scan(-1);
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
