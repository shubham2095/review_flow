import 'gbp_models.dart';

/// A person or business on a receipt.
class ReceiptParty {
  const ReceiptParty({
    this.name = '',
    this.address = '',
    this.gstin = '',
    this.taxDetails = '',
    this.email = '',
    this.phone = '',
  });

  factory ReceiptParty.fromJson(Map<String, dynamic> j) => ReceiptParty(
    name: asStr(j['company_name']).isNotEmpty
        ? asStr(j['company_name'])
        : asStr(j['name']),
    address: asStr(j['address']),
    gstin: asStr(j['gstin']),
    taxDetails: asStr(j['tax_details']),
    email: asStr(j['email']),
    phone: asStr(j['phone']),
  );

  final String name;
  final String address;
  final String gstin;
  final String taxDetails;
  final String email;
  final String phone;
}

class ReceiptLine {
  const ReceiptLine(this.description, this.amountMinor);

  final String description;
  final int amountMinor;
}

/// 1250000 paise as "₹12,500.00", with Indian digit grouping (12,50,000).
String formatMoney(int minor, [String currency = 'INR']) {
  final negative = minor < 0;
  final abs = minor.abs();
  final whole = (abs ~/ 100).toString();
  final paise = (abs % 100).toString().padLeft(2, '0');
  String grouped;
  if (currency == 'INR' && whole.length > 3) {
    final last3 = whole.substring(whole.length - 3);
    var rest = whole.substring(0, whole.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  } else {
    grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }
  final symbol = currency == 'INR'
      ? '₹'
      : (currency == 'USD' ? r'$' : '$currency ');
  return '${negative ? '-' : ''}$symbol$grouped.$paise';
}

/// "Growth plan (1 month)" becomes "(6 months)" when the real period is 6
/// months: older receipts kept the wrong word. The same rule as the web.
String fixLineDescription(String description, String duration) {
  if (duration.isEmpty) return description;
  final tail = RegExp(
    r'\((?:\d+\s*(?:month|months|year|years)|monthly|yearly|quarterly|half[_\s-]?yearly)\)\s*$',
    caseSensitive: false,
  );
  return tail.hasMatch(description)
      ? description.replaceFirst(tail, '($duration)')
      : '$description ($duration)';
}

/// What a billing receipt shows, from one entry of GET /billing/invoices.
class Receipt {
  const Receipt({
    required this.number,
    required this.status,
    required this.total,
    this.issuedAt,
    this.currency = 'INR',
    this.seller = const ReceiptParty(),
    this.customer = const ReceiptParty(),
    this.planName = '',
    this.duration = '',
    this.periodStart,
    this.periodEnd,
    this.lines = const [],
    this.subtotal = '',
    this.tax = '',
    this.gstRate = '',
  });

  /// [duration] is the real length ("6 months") worked out by the caller.
  factory Receipt.fromJson(Map<String, dynamic> j, {String duration = ''}) {
    final meta = asMap(j['meta']);
    final currency = asStr(j['currency']).isEmpty
        ? 'INR'
        : asStr(j['currency']);
    String money(String text, dynamic minor) => text.isNotEmpty
        ? text
        : (minor == null ? '' : formatMoney(asInt(minor), currency));
    final rate = meta['gst_rate'];
    return Receipt(
      number: asStr(j['number']),
      status: asStr(j['status']),
      issuedAt: asDate(j['issued_at']),
      currency: currency,
      seller: ReceiptParty.fromJson(asMap(meta['seller'])),
      customer: ReceiptParty.fromJson(asMap(meta['customer'])),
      planName: asStr(meta['plan_name']),
      duration: duration,
      periodStart: asDate(meta['period_start']),
      periodEnd: asDate(meta['period_end']),
      lines: [
        for (final li in asMaps(j['line_items']))
          ReceiptLine(
            fixLineDescription(asStr(li['description']), duration),
            asInt(li['amount_minor']),
          ),
      ],
      subtotal: money(asStr(j['subtotal']), j['subtotal_minor']),
      tax: money(asStr(j['tax']), j['tax_minor']),
      total: money(asStr(j['total']), j['total_minor']),
      gstRate: rate == null ? '' : asStr(rate),
    );
  }

  final String number;
  final String status;
  final DateTime? issuedAt;
  final String currency;
  final ReceiptParty seller;
  final ReceiptParty customer;
  final String planName;
  final String duration;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final List<ReceiptLine> lines;
  final String subtotal;
  final String tax;
  final String total;
  final String gstRate;

  bool get paid => status == 'paid';
}
