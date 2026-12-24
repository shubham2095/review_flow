import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/whatsapp_models.dart';
import '../services/access_problem.dart';
import '../services/api_service.dart';
import '../services/flow_steps.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import '../widgets/date_format.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_view.dart';
import 'whatsapp_bots_screen.dart' show workflowBadge;
import '../widgets/wa_ui.dart';

/// One automation: what starts it, whether it is on, and its run history.
/// The flow itself is edited on the web; here it can be switched on or off.
class WhatsAppWorkflowScreen extends StatefulWidget {
  const WhatsAppWorkflowScreen({
    super.key,
    required this.workflowId,
    this.loadFlow,
    this.loadRuns,
  });

  /// Replace the server calls (tests).
  final Future<WaWorkflow> Function(String id)? loadFlow;
  final Future<WaExecutionPage> Function(String id)? loadRuns;

  final String workflowId;

  @override
  State<WhatsAppWorkflowScreen> createState() => _WhatsAppWorkflowScreenState();
}

class _WhatsAppWorkflowScreenState extends State<WhatsAppWorkflowScreen> {
  final _scroll = ScrollController();
  WaWorkflow? _flow;
  List<WaExecution> _runs = [];
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final flow = await (widget.loadFlow ?? WhatsAppService.workflow)(
        widget.workflowId,
      );
      final runs = await (widget.loadRuns ?? WhatsAppService.executions)(
        widget.workflowId,
      );
      if (!mounted) return;
      setState(() {
        _flow = flow;
        _runs = runs.items;
        _page = runs.page;
        _hasMore = runs.hasMore;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final res = await WhatsAppService.executions(
        widget.workflowId,
        page: _page + 1,
      );
      if (!mounted) return;
      setState(() {
        final have = _runs.map((r) => r.id).toSet();
        _runs = [..._runs, ...res.items.where((r) => !have.contains(r.id))];
        _page = res.page;
        _hasMore = res.hasMore;
      });
    } catch (_) {
      // The next scroll tries again.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    showToast(context, text);
  }

  Future<bool> _confirm(
    String title,
    String text,
    String action, {
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: bad) : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  Future<void> _activate(WaWorkflow w) async {
    if (!await _confirm(
      'Turn on "${w.name}"?',
      'It starts running right away for ${w.triggerLabel.toLowerCase()}.',
      'Turn on',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final fresh = await WhatsAppService.activateWorkflow(w.id);
      if (mounted) setState(() => _flow = fresh);
      _snack('Automation is on.');
    } catch (e) {
      _snack(errorLine(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pause(WaWorkflow w) async {
    if (!await _confirm(
      'Pause "${w.name}"?',
      'It stops starting for new contacts. You can turn it on again later.',
      'Pause',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final fresh = await WhatsAppService.pauseWorkflow(w.id);
      if (mounted) setState(() => _flow = fresh);
      _snack('Automation paused.');
    } catch (e) {
      _snack(errorLine(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(WaWorkflow w) async {
    if (!await _confirm(
      'Delete this draft?',
      'The draft automation is removed.',
      'Delete',
      danger: true,
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await WhatsAppService.deleteWorkflow(w.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _snack(errorLine(e));
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _body(WaWorkflow w) {
    // Rows: the summary card, the "Run history" title, an empty note when it
    // has not run, then one row per run (built lazily as they scroll into
    // view), then a spinner while the next page loads.
    final lead = _runs.isEmpty ? 3 : 2;
    return RefreshIndicator(
      color: brand,
      onRefresh: _load,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: lead + _runs.length + (_loadingMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i == 0) return _summary(w);
          if (i == 1) {
            return SectionTitle(
              'Run history',
              padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
              trailing: w.executionsCount > 0
                  ? InfoChip(
                      '${w.executionsCount} '
                      '${w.executionsCount == 1 ? 'run' : 'runs'}',
                    )
                  : null,
            );
          }
          if (_runs.isEmpty && i == 2) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'It has not run yet.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(color: muted),
              ),
            );
          }
          final k = i - lead;
          if (k >= _runs.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          return _runRow(_runs[k]);
        },
      ),
    );
  }

  Widget _summary(WaWorkflow w) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  w.name,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: ink,
                  ),
                ),
              ),
              workflowBadge(w.status),
            ],
          ),
          if (w.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              w.description,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: muted,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Starts when',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          Text(
            w.triggerLabel,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            [
              '${w.nodesCount} steps',
              'ran ${w.executionsCount} ${w.executionsCount == 1 ? 'time' : 'times'}',
              if (w.activatedAt != null) 'on since ${fmtDate(w.activatedAt!)}',
            ].join(' · '),
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
          ),
          ..._stepsBlock(w),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: brand.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const ExcludeSemantics(
                  child: Icon(
                    Icons.desktop_windows_outlined,
                    size: 16,
                    color: brand,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'The steps of an automation are edited on the Eydia website.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What the automation does, step by step, read only.
  List<Widget> _stepsBlock(WaWorkflow w) {
    final rows = flowRows(w.steps, w.edges);
    if (rows.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      Text(
        'Then it does',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: muted,
        ),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < rows.length; i++) _stepRow(i + 1, rows[i]),
    ];
  }

  Widget _stepRow(int n, FlowRow r) {
    final title = flowStepTitle(r.step);
    final detail = flowStepDetail(r.step);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          'Step $n${r.branch.isEmpty ? '' : ', if ${r.branch.toLowerCase()}'}: '
          '$title${detail.isEmpty ? '' : ', $detail'}',
      child: Padding(
        padding: EdgeInsets.fromLTRB(r.depth * 18.0, 0, 0, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: brand.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Text(
                '$n',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: brand,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (r.branch.isNotEmpty) 'If ${r.branch.toLowerCase()}:',
                      title,
                    ].join(' '),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        height: 1.3,
                        color: muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _runRow(WaExecution r) {
    final label = executionStatusLabel(r.status);
    final color = switch (r.status) {
      'completed' => good,
      'failed' => bad,
      'running' || 'waiting' => brand,
      _ => muted,
    };
    final when = r.startedAt == null ? '' : fmtDateTime(r.startedAt!);
    return Semantics(
      container: true,
      label: [r.who, label, when].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: cardDecoration(),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.who,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (when.isNotEmpty)
                      Text(
                        when,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label, color),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _actions(WaWorkflow w) {
    final children = <Widget>[
      if (w.isActive)
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _pause(w),
            icon: const Icon(Icons.pause_rounded),
            label: const Text('Pause'),
          ),
        ),
      if (w.canActivate)
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _activate(w),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(w.status == 'paused' ? 'Turn on again' : 'Turn on'),
          ),
        ),
      if (w.canDelete)
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _delete(w),
            style: OutlinedButton.styleFrom(foregroundColor: bad),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete draft'),
          ),
        ),
    ];
    if (children.isEmpty) return null;
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(const SizedBox(width: 10));
      spaced.add(children[i]);
    }
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(children: spaced),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = _flow;
    final error = _error;
    Widget body;
    if (_loading) {
      body = const SkeletonList(count: 3, itemHeight: 82, headerHeight: 190);
    } else if (error != null && w == null) {
      final access = accessProblem(error);
      body = Center(
        child: SingleChildScrollView(
          child: access != null
              ? StateView(
                  icon: access.icon,
                  title: access.title,
                  text: access.text,
                )
              : StateView.error(
                  title: 'Could not load this automation',
                  text: friendlyException(error).message,
                  onRetry: () {
                    setState(() => _loading = true);
                    _load();
                  },
                ),
        ),
      );
    } else {
      body = _body(w!);
    }
    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        title: Text(
          'Automation',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
      ),
      body: body,
      bottomNavigationBar: w == null ? null : _actions(w),
    );
  }
}

/// "waiting_reply" becomes "Waiting reply"; empty stays a dash.
String executionStatusLabel(String status) => status.isEmpty
    ? '—'
    : status[0].toUpperCase() + status.substring(1).replaceAll('_', ' ');
