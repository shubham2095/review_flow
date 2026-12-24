import '../models/whatsapp_models.dart';
import 'inbox_tools.dart' show csvCell, csvStamp;

// The CSV reports of campaigns and bulk sends. The columns are the ones the web
// app's "Download report" has. Free of widgets so they can be tested alone.

/// delivered out of total as "12.50%", the way the web shows it.
String deliveryPercent(int total, int delivered) =>
    total <= 0 ? '0.00%' : '${(delivered / total * 100).toStringAsFixed(2)}%';

String _csv(List<List<String>> rows) =>
    rows.map((r) => r.map(csvCell).join(',')).join('\n');

/// A file-name safe form of a campaign name ("Diwali offer!" -> "Diwali_offer").
String _fileSafe(String name) {
  final s = name
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return s.isEmpty ? 'campaign' : (s.length > 40 ? s.substring(0, 40) : s);
}

/// One campaign: a header line and one line of figures.
String campaignReportCsv(WaCampaign c) => _csv([
  [
    'Campaign',
    'Status',
    'Total Numbers',
    'Sent',
    'Delivered',
    'Read',
    'Failed',
    'Replied',
    'Delivery %',
    'Created',
  ],
  [
    c.name,
    c.status,
    '${c.total}',
    '${c.sent}',
    '${c.delivered}',
    '${c.read}',
    '${c.failed}',
    '${c.replied}',
    deliveryPercent(c.total, c.delivered),
    csvStamp(c.createdAt),
  ],
]);

String campaignReportFileName(WaCampaign c) =>
    'campaign_${_fileSafe(c.name)}.csv';

/// Every campaign, one line each, numbered.
String allCampaignsCsv(List<WaCampaign> list) => _csv([
  [
    '#',
    'Campaign',
    'Template',
    'Status',
    'Total Numbers',
    'Sent',
    'Delivered',
    'Read',
    'Failed',
    'Replied',
    'Delivery %',
    'Created',
  ],
  for (var i = 0; i < list.length; i++)
    [
      '${i + 1}',
      list[i].name,
      list[i].templateName,
      list[i].status,
      '${list[i].total}',
      '${list[i].sent}',
      '${list[i].delivered}',
      '${list[i].read}',
      '${list[i].failed}',
      '${list[i].replied}',
      deliveryPercent(list[i].total, list[i].delivered),
      csvStamp(list[i].createdAt),
    ],
]);

String allCampaignsFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'campaigns_report_${now.year}-${two(now.month)}-${two(now.day)}.csv';
}

/// One bulk send: who it went to, how each message went and why one failed.
String bulkReportCsv(WaBulkSend b) => _csv([
  ['Phone', 'Status', 'Error'],
  for (final r in b.recipients)
    [
      r.phone.isEmpty ? '' : '+${r.phone.replaceAll(RegExp(r'\D'), '')}',
      r.status,
      r.error,
    ],
]);

String bulkReportFileName(WaBulkSend b) {
  final d = b.createdAt;
  String two(int n) => n.toString().padLeft(2, '0');
  final day = d == null ? '' : '_${d.year}-${two(d.month)}-${two(d.day)}';
  return 'bulk_send_${_fileSafe(b.template)}$day.csv';
}
