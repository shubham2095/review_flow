import '../models/whatsapp_models.dart';

/// One line of an automation read from top to bottom.
class FlowRow {
  const FlowRow(this.step, {this.branch = '', this.depth = 0});

  final WaFlowStep step;

  /// "Yes" or "No" when this step is reached from a condition's branch.
  final String branch;

  /// 0 on the main path, one more for each branch it sits under.
  final int depth;
}

/// The steps of an automation in the order a customer would go through them.
/// The trigger itself is left out (the page already says what starts it). A
/// step that is not connected to anything is added at the end, so nothing the
/// web shows is lost.
List<FlowRow> flowRows(List<WaFlowStep> steps, List<WaFlowEdge> edges) {
  final byKey = {for (final s in steps) s.key: s};
  final out = <String, List<WaFlowEdge>>{};
  final hasIncoming = <String>{};
  for (final e in edges) {
    if (!byKey.containsKey(e.from) || !byKey.containsKey(e.to)) continue;
    out.putIfAbsent(e.from, () => []).add(e);
    hasIncoming.add(e.to);
  }

  var starts = steps.where((s) => s.isEntry).toList();
  if (starts.isEmpty) {
    starts = steps.where((s) => s.family == 'trigger').toList();
  }
  if (starts.isEmpty) {
    starts = steps.where((s) => !hasIncoming.contains(s.key)).toList();
  }

  final rows = <FlowRow>[];
  final seen = <String>{};

  void walk(WaFlowStep s, String branch, int depth) {
    if (!seen.add(s.key)) return;
    if (s.family != 'trigger') {
      rows.add(FlowRow(s, branch: branch, depth: depth));
    }
    final next = out[s.key] ?? const [];
    final branching = next.any((e) => e.branchLabel.isNotEmpty);
    for (final e in next) {
      walk(
        byKey[e.to]!,
        e.branchLabel,
        branching && e.branchLabel.isNotEmpty ? depth + 1 : depth,
      );
    }
  }

  for (final s in starts) {
    walk(s, '', 0);
  }
  for (final s in steps) {
    if (!seen.contains(s.key) && s.family != 'trigger') {
      seen.add(s.key);
      rows.add(FlowRow(s));
    }
  }
  return rows;
}

/// "Send a message", "Wait", "Add the tag" ...
String flowStepTitle(WaFlowStep s) => switch (s.type) {
  'send_message' => 'Send a message',
  'send_template' => 'Send a template',
  'add_tag' => 'Add the tag',
  'remove_tag' => 'Remove the tag',
  'assign_agent' => 'Assign to an agent',
  'update_contact' => 'Update the contact',
  'webhook' => 'Call a webhook',
  'condition_has_tag' => 'Check: has the tag?',
  'condition_keyword' => 'Check: the message says',
  'wait' => 'Wait',
  'wait_for_reply' => 'Wait for a reply',
  _ => _humanise(s.type),
};

/// The setting that goes with the step: the message text, the tag, the delay.
String flowStepDetail(WaFlowStep s) {
  String c(String key) => (s.config[key] ?? '').toString().trim();
  switch (s.type) {
    case 'send_message':
      return c('message');
    case 'send_template':
      return c('template_name');
    case 'add_tag' || 'remove_tag' || 'condition_has_tag':
      return c('tag');
    case 'condition_keyword':
      return c('keyword');
    case 'assign_agent':
      return c('agent_email');
    case 'webhook':
      return c('url');
    case 'wait':
      return _minutes(int.tryParse(c('minutes')));
    default:
      return '';
  }
}

String _minutes(int? m) {
  if (m == null || m <= 0) return '';
  if (m % 1440 == 0) {
    final d = m ~/ 1440;
    return '$d ${d == 1 ? 'day' : 'days'}';
  }
  if (m % 60 == 0) {
    final h = m ~/ 60;
    return '$h ${h == 1 ? 'hour' : 'hours'}';
  }
  return '$m ${m == 1 ? 'minute' : 'minutes'}';
}

String _humanise(String type) {
  if (type.isEmpty) return 'Step';
  final t = type.replaceAll('_', ' ');
  return t[0].toUpperCase() + t.substring(1);
}
