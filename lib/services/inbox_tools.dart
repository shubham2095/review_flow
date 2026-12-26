import 'package:shared_preferences/shared_preferences.dart';

import '../models/whatsapp_models.dart';

// Small tools for the Inbox: pinned chats, the filter by agent and the chat
// report. Kept free of widgets so they can be tested on their own.

/// "Unassigned" in the agent filter (null means every agent).
const kUnassignedAgent = '';

/// Keeps the chats of one agent (matched by name, as the web does), or the
/// chats nobody has taken when [agent] is [kUnassignedAgent]. Null keeps all.
List<WaConversation> filterByAgent(List<WaConversation> chats, String? agent) {
  if (agent == null) return chats;
  if (agent == kUnassignedAgent) {
    return chats.where((c) => c.agentName.trim().isEmpty).toList();
  }
  final want = agent.trim().toLowerCase();
  return chats.where((c) => c.agentName.trim().toLowerCase() == want).toList();
}

/// The chats from the latest message to the oldest. The server lists hot
/// leads first and the newest after them; the Inbox shows the newest first.
/// A chat with no message time goes last. Chats with the same time stay in the
/// order they came in.
List<WaConversation> newestFirst(List<WaConversation> chats) {
  final indexed = [for (var i = 0; i < chats.length; i++) (i, chats[i])];
  indexed.sort((a, b) {
    final x = a.$2.lastMessageAt;
    final y = b.$2.lastMessageAt;
    if (x == null && y == null) return a.$1.compareTo(b.$1);
    if (x == null) return 1;
    if (y == null) return -1;
    final byTime = y.compareTo(x);
    return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Pinned chats first. The order inside each group stays as it was.
List<WaConversation> pinnedFirst(
  List<WaConversation> chats,
  Set<String> pinned,
) {
  if (pinned.isEmpty) return chats;
  return [
    ...chats.where((c) => pinned.contains(c.id)),
    ...chats.where((c) => !pinned.contains(c.id)),
  ];
}

/// Pinned chats are a convenience of this phone (the server has no such
/// thing): the ids are kept per signed-in account, so two people sharing a phone
/// do not see each other's pins.
class WaPins {
  WaPins._();

  static String _key(String userId) => 'wa_pinned_chats_$userId';

  static Future<Set<String>> load(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_key(userId)) ?? const []).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> save(String userId, Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (ids.isEmpty) {
        await prefs.remove(_key(userId));
      } else {
        await prefs.setStringList(_key(userId), ids.toList());
      }
    } catch (_) {
      // The pins stay for this session; saving is a convenience.
    }
  }
}

/// A CSV cell: quoted when it holds a comma, quote or line break. A cell that
/// starts with = + - or @ is shown as text, because a spreadsheet would run it
/// as a formula and customers choose their own names and messages.
String csvCell(String value) {
  var v = value.replaceAll('\r', ' ');
  if (v.isNotEmpty && '=+-@'.contains(v[0]) && !_isPhoneLike(v)) {
    v = "'$v";
  }
  if (RegExp(r'[",\n]').hasMatch(v)) {
    v = '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

/// "+919876543210" is a number to keep as it is, not a formula.
bool _isPhoneLike(String v) => RegExp(r'^\+\d{6,15}$').hasMatch(v);

String _two(int n) => n.toString().padLeft(2, '0');

/// "2026-12-24 14:05", or empty.
String csvStamp(DateTime? d) => d == null
    ? ''
    : '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';

/// The Inbox report: one line per chat with the same columns as the web's
/// "Download report" (Contact, Phone, Status, Unread, Agent, Last message,
/// Last activity).
String chatReportCsv(List<WaConversation> chats) {
  const headers = [
    'Contact',
    'Phone',
    'Status',
    'Unread',
    'Agent',
    'Last message',
    'Last activity',
  ];
  final rows = <List<String>>[
    headers,
    for (final c in chats)
      [
        c.contact.name.trim().isEmpty ? 'Unknown' : c.contact.name.trim(),
        c.contact.phone.isEmpty
            ? ''
            : '+${c.contact.phone.replaceAll(RegExp(r'\D'), '')}',
        c.status,
        '${c.unread}',
        c.agentName,
        c.preview,
        csvStamp(c.lastMessageAt),
      ],
  ];
  return rows.map((r) => r.map(csvCell).join(',')).join('\n');
}

/// "chat_report_2026-12-24.csv".
String chatReportFileName(DateTime now) =>
    'chat_report_${now.year}-${_two(now.month)}-${_two(now.day)}.csv';
