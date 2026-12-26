// Reading a CSV of contacts for "Import contacts". Free of widgets and of the
// network so it can be tested on its own. The columns and the rules follow the
// web app's Contacts page (phone, name, email, company, tags), with a few
// extra guards so one bad row cannot make the server refuse the whole file.

/// One person from the file, ready to send to POST /contacts/import.
class ContactImportRow {
  const ContactImportRow({
    required this.phone,
    this.name = '',
    this.email = '',
    this.company = '',
    this.tags = '',
  });

  /// Digits, with a leading plus when the file had one.
  final String phone;
  final String name;
  final String email;
  final String company;

  /// "vip, delhi": comma separated, as the server keeps it.
  final String tags;

  String get digits => phone.replaceAll(RegExp(r'\D'), '');

  Map<String, dynamic> toJson() => {
    'phone': phone,
    if (name.isNotEmpty) 'name': name,
    if (email.isNotEmpty) 'email': email,
    if (company.isNotEmpty) 'company': company,
    if (tags.isNotEmpty) 'tag_list': tags,
  };

  ContactImportRow withPhone(String value) => ContactImportRow(
    phone: value,
    name: name,
    email: email,
    company: company,
    tags: tags,
  );
}

/// What was found in a file.
class ContactImportPlan {
  const ContactImportPlan({
    required this.rows,
    this.skippedInvalid = 0,
    this.duplicates = 0,
    this.emailsDropped = 0,
    this.hadHeader = false,
  });

  /// The people that will be sent.
  final List<ContactImportRow> rows;

  /// Lines without a usable number (under 10 or over 15 digits).
  final int skippedInvalid;

  /// Lines that repeat a number already seen earlier in the file.
  final int duplicates;

  /// Emails that did not look like an email: the person is kept, the email is
  /// left out.
  final int emailsDropped;
  final bool hadHeader;

  /// Numbers that have 10 digits and no plus: WhatsApp needs the country code
  /// in front (91 for India), so the person is asked about it.
  int get withoutCountryCode => rows
      .where((r) => !r.phone.startsWith('+') && r.digits.length == 10)
      .length;
}

const _aliases = <String, List<String>>{
  'phone': [
    'phone',
    'mobile',
    'number',
    'whatsapp',
    'phone number',
    'mobile number',
    'whatsapp number',
    'contact number',
    'phone no',
    'mobile no',
  ],
  'name': ['name', 'full name'],
  'email': ['email', 'e-mail', 'email address'],
  'company': ['company', 'organization', 'organisation'],
  'tags': ['tags', 'tag', 'labels'],
};

/// The delimiter used by the first line: comma, semicolon or tab, whichever
/// appears most outside quotes (comma when there is none).
String detectDelimiter(String firstLine) {
  final counts = {',': 0, ';': 0, '\t': 0};
  var inQuotes = false;
  for (var i = 0; i < firstLine.length; i++) {
    final ch = firstLine[i];
    if (ch == '"') {
      inQuotes = !inQuotes;
    } else if (!inQuotes && counts.containsKey(ch)) {
      counts[ch] = counts[ch]! + 1;
    }
  }
  var best = ',';
  for (final e in counts.entries) {
    if (e.value > counts[best]!) best = e.key;
  }
  return best;
}

/// One line split into cells. Quoted cells may hold the delimiter; a doubled
/// quote inside quotes is a quote.
List<String> splitCsvLine(String line, [String delimiter = ',']) {
  final out = <String>[];
  final cur = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
        cur.write('"');
        i++;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (!inQuotes && ch == delimiter) {
      out.add(cur.toString().trim());
      cur.clear();
    } else {
      cur.write(ch);
    }
  }
  out.add(cur.toString().trim());
  return out;
}

final _emailShape = RegExp(r'^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]{2,}$');

/// "vip | delhi;lead" becomes "vip, delhi, lead" (no repeats, at most 500
/// characters, the most the server keeps).
String cleanTags(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final piece in raw.split(RegExp(r'[,;|]'))) {
    final t = piece.trim();
    if (t.isNotEmpty && seen.add(t.toLowerCase())) out.add(t);
  }
  final text = out.join(', ');
  return text.length <= 500 ? text : text.substring(0, 500).trimRight();
}

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// Reads the text of a CSV file. The first line is a header when one of its
/// cells is a known column name; without one the columns are phone, name,
/// email, company, tags in that order.
ContactImportPlan parseContactsCsv(String text) {
  final lines = text
      .replaceFirst('\uFEFF', '')
      .split(RegExp(r'\r?\n'))
      .where((l) => l.trim().isNotEmpty)
      .toList();
  if (lines.isEmpty) return const ContactImportPlan(rows: []);

  final delimiter = detectDelimiter(lines.first);
  final first = splitCsvLine(
    lines.first,
    delimiter,
  ).map((c) => c.toLowerCase()).toList();
  final hasHeader = first.any((c) => _aliases.values.any((a) => a.contains(c)));

  var index = <String, int>{
    'phone': 0,
    'name': 1,
    'email': 2,
    'company': 3,
    'tags': 4,
  };
  if (hasHeader) {
    index = {};
    for (final e in _aliases.entries) {
      final i = first.indexWhere(e.value.contains);
      if (i >= 0) index[e.key] = i;
    }
    // A header with no phone column cannot be read.
    if (!index.containsKey('phone')) {
      return ContactImportPlan(
        rows: const [],
        skippedInvalid: lines.length - 1,
        hadHeader: true,
      );
    }
  }

  String cell(List<String> cols, String field) {
    final i = index[field];
    return i == null || i >= cols.length ? '' : cols[i];
  }

  final rows = <ContactImportRow>[];
  final seen = <String>{};
  var invalid = 0;
  var duplicates = 0;
  var emailsDropped = 0;

  for (final line in hasHeader ? lines.skip(1) : lines) {
    final cols = splitCsvLine(line, delimiter);
    // A spreadsheet can save a number as 919876543210.0: the ".0" is not
    // two more digits.
    // A spreadsheet can save a number as 919876543210.0: the ".0" is not
    // two more digits.
    final raw = cell(cols, 'phone').replaceFirst(RegExp(r'\.0+$'), '');
    final hasPlus = raw.trimLeft().startsWith('+');
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    // 09876543210 and 00919876543210: the leading zeros are how the number is
    // dialled in the country, not part of it. (With a plus they are kept.)
    if (!hasPlus) digits = digits.replaceFirst(RegExp(r'^0+'), '');
    if (digits.length < 10 || digits.length > 15) {
      invalid++;
      continue;
    }
    if (!seen.add(digits)) {
      duplicates++;
      continue;
    }
    var email = cell(cols, 'email');
    if (email.isNotEmpty && !_emailShape.hasMatch(email)) {
      emailsDropped++;
      email = '';
    }
    rows.add(
      ContactImportRow(
        phone: hasPlus ? '+$digits' : digits,
        name: _clip(cell(cols, 'name'), 255),
        email: _clip(email, 255),
        company: _clip(cell(cols, 'company'), 255),
        tags: cleanTags(cell(cols, 'tags')),
      ),
    );
  }
  return ContactImportPlan(
    rows: rows,
    skippedInvalid: invalid,
    duplicates: duplicates,
    emailsDropped: emailsDropped,
    hadHeader: hasHeader,
  );
}

/// Puts [code] ("91" or "+91") in front of every 10-digit number that has no
/// plus. Numbers that already carry a code are left alone. A blank or
/// non-numeric [code] changes nothing.
List<ContactImportRow> withCountryCode(
  List<ContactImportRow> rows,
  String code,
) {
  final c = code.replaceAll(RegExp(r'\D'), '');
  if (c.isEmpty || c.length > 4) return rows;
  return [
    for (final r in rows)
      if (!r.phone.startsWith('+') && r.digits.length == 10)
        r.withPhone('+$c${r.digits}')
      else
        r,
  ];
}

/// The rows cut into batches of at most [size], so a large file goes in a few
/// calls (the server takes up to 5000 at once).
List<List<ContactImportRow>> chunkRows(
  List<ContactImportRow> rows, [
  int size = 500,
]) {
  final out = <List<ContactImportRow>>[];
  for (var i = 0; i < rows.length; i += size) {
    out.add(rows.sublist(i, i + size > rows.length ? rows.length : i + size));
  }
  return out;
}

/// What the server answered, added up over the batches.
class ContactImportTotals {
  const ContactImportTotals({
    this.created = 0,
    this.updated = 0,
    this.skipped = 0,
  });

  final int created;
  final int updated;
  final int skipped;

  ContactImportTotals operator +(ContactImportTotals o) => ContactImportTotals(
    created: created + o.created,
    updated: updated + o.updated,
    skipped: skipped + o.skipped,
  );
}

/// The same five people the web app offers as its sample file.
const sampleContactsCsv =
    'phone,name,email,company,tags\n'
    '919876543210,Rahul Sharma,rahul@example.com,Acme Inc,vip\n'
    '919812345678,Priya Verma,priya@example.com,Zenith Co,customer\n'
    '918800112233,Amit Yadav,amit@example.com,Nova Pvt Ltd,lead\n'
    '917722334455,Sneha Gupta,sneha@example.com,Bright Solutions,customer\n'
    '919911223344,Vikas Singh,vikas@example.com,Delta Systems,vip\n';

const sampleContactsFileName = 'sample-contacts.csv';

/// Whether [contact tags] hold [tag], ignoring capitals (the filter by tag).
bool hasTag(List<String> tags, String tag) {
  final want = tag.trim().toLowerCase();
  return tags.any((t) => t.trim().toLowerCase() == want);
}
