import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_ai_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';
import 'admin_dashboard_screen.dart' show AdminStatTile, adminTileGrid;

/// What the AI providers (Gemini, OpenAI, Anthropic) have cost, by provider and
/// model, with a 30-day chart, the image spend and where each provider stands.
/// Read only. The numbers are an estimate from Eydia's own per-call ledger.
class AdminAiInsightsScreen extends StatefulWidget {
  const AdminAiInsightsScreen({super.key, this.load});

  /// The server call; replaceable in tests.
  final Future<AdminAiInsights> Function(String range)? load;

  @override
  State<AdminAiInsightsScreen> createState() => _AdminAiInsightsScreenState();
}

class _AdminAiInsightsScreenState extends State<AdminAiInsightsScreen> {
  AdminAiInsights? _data;
  String _range = '30d';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final range = _range;
    try {
      final d = await (widget.load ?? _defaultLoad)(range);
      if (!mounted || range != _range) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted && range == _range) {
        setState(() => _error = friendlyException(e).message);
      }
    } finally {
      if (mounted && range == _range) setState(() => _loading = false);
    }
  }

  static Future<AdminAiInsights> _defaultLoad(String range) =>
      AdminService.aiInsights(range: range);

  void _pick(String range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _loading = true;
    });
    _load();
  }

  TextStyle _text(double size, {FontWeight? weight, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? muted,
        height: 1.4,
      );

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: surface,
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading && d == null
            ? const SkeletonList(count: 4, itemHeight: 110, headerHeight: 90)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _RangeChips(value: _range, onPick: _pick),
                  const SizedBox(height: 14),
                  if (_error != null && d == null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load AI insights',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (d != null) ...[
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(_error!, style: _text(12.5, color: bad)),
                      ),
                    ..._sections(d),
                  ],
                ],
              ),
      ),
    );
  }

  List<Widget> _sections(AdminAiInsights d) {
    return [
      FadeIn(
        child: adminTileGrid(
          children: [
            AdminStatTile(
              label: _rangeLabel(d.range),
              value: fmtInr(d.rangeTotal.inr),
              icon: Icons.date_range_rounded,
              color: brand,
              note: fmtUsd(d.rangeTotal.usd),
            ),
            AdminStatTile(
              label: 'Today',
              value: fmtInr(d.today.inr),
              icon: Icons.today_rounded,
              color: good,
              note: fmtUsd(d.today.usd),
            ),
            AdminStatTile(
              label: 'This month',
              value: fmtInr(d.monthToDate.inr),
              icon: Icons.calendar_month_rounded,
              color: royalIndigo,
              note: fmtUsd(d.monthToDate.usd),
            ),
            AdminStatTile(
              label: 'All time',
              value: fmtInr(d.allTime.inr),
              icon: Icons.savings_rounded,
              color: warn,
              note: fmtUsd(d.allTime.usd),
            ),
          ],
        ),
      ),
      if (!d.hasSpend)
        const Padding(
          padding: EdgeInsets.only(top: 18),
          child: AdminMessage(
            icon: Icons.insights_outlined,
            title: 'No AI use recorded yet',
            text: 'Spend shows up here once the AI has been used.',
          ),
        )
      else ...[
        const _Heading('Last 30 days'),
        _DailyChart(days: d.daily),
        if (d.byProvider.isNotEmpty) ...[
          const _Heading('By provider'),
          _SpendList(
            rows: d.byProvider,
            nameOf: (r) => aiProviderLabel(r.provider),
          ),
        ],
        if (d.byModel.isNotEmpty) ...[
          const _Heading('By model'),
          _SpendList(
            rows: d.byModel,
            nameOf: (r) => r.model.isEmpty ? 'Unknown model' : r.model,
            subtitleOf: (r) => aiProviderLabel(r.provider),
          ),
        ],
        if (d.imageCount > 0) ...[
          const _Heading('Images'),
          _ImagesCard(data: d),
        ],
      ],
      const _Heading('Providers'),
      for (final p in d.providers) _ProviderTile(state: p),
      if (d.note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
          child: Text(d.note, style: _text(11.5)),
        ),
    ];
  }

  String _rangeLabel(String range) => switch (range) {
    '7d' => 'Last 7 days',
    'mtd' => 'This month',
    'all' => 'All time',
    _ => 'Last 30 days',
  };
}

class _RangeChips extends StatelessWidget {
  const _RangeChips({required this.value, required this.onPick});

  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (key, label) in kAiRanges)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: value == key,
                onSelected: (_) => onPick(key),
              ),
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: ink,
          ),
        ),
      ),
    );
  }
}

/// One thin bar per day. Tall means more spend; the biggest day is full height.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.days});

  final List<AiDay> days;

  @override
  Widget build(BuildContext context) {
    final fractions = barFractions([for (final d in days) d.costUsd]);
    final peak = days.fold<double>(0, (m, d) => d.costUsd > m ? d.costUsd : m);
    return Semantics(
      container: true,
      label:
          'Daily AI spend over the last ${days.length} days. The highest '
          'day was ${fmtUsd(peak)}.',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: 90,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final f in fractions)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: FractionallySizedBox(
                            heightFactor: f < 0.03 ? 0.03 : f,
                            child: Container(
                              decoration: BoxDecoration(
                                color: f == 0
                                    ? track
                                    : brand.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Highest day: ${fmtUsd(peak)}',
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Provider or model rows: name, calls and tokens, the cost, and a bar showing
/// the share of the biggest.
class _SpendList extends StatelessWidget {
  const _SpendList({required this.rows, required this.nameOf, this.subtitleOf});

  final List<AiSpendRow> rows;
  final String Function(AiSpendRow) nameOf;
  final String Function(AiSpendRow)? subtitleOf;

  @override
  Widget build(BuildContext context) {
    final fractions = barFractions([for (final r in rows) r.costInr]);
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nameOf(rows[i]),
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: ink,
                            ),
                          ),
                          if (subtitleOf != null)
                            Text(
                              subtitleOf!(rows[i]),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          fmtInr(rows[i].costInr),
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: ink,
                          ),
                        ),
                        Text(
                          fmtUsd(rows[i].costUsd),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fractions[i],
                    minHeight: 6,
                    backgroundColor: track,
                    color: brand,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _detail(rows[i]),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _detail(AiSpendRow r) {
    final parts = <String>[
      '${fmtCount(r.calls)} ${r.calls == 1 ? 'call' : 'calls'}',
      if (r.inputTokens + r.outputTokens > 0)
        '${fmtCount(r.inputTokens)} in, ${fmtCount(r.outputTokens)} out tokens',
      if (r.images > 0) '${fmtCount(r.images)} images',
    ];
    return parts.join(' · ');
  }
}

class _ImagesCard extends StatelessWidget {
  const _ImagesCard({required this.data});

  final AdminAiInsights data;

  @override
  Widget build(BuildContext context) {
    final withImages = [
      for (final r in data.imageByProvider)
        if (r.images > 0) r,
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kv('Images made', fmtCount(data.imageCount)),
          _kv('Spent on images', fmtInr(data.imageTotal.inr)),
          _kv('Average per image', fmtInr(data.imageAverage.inr)),
          if (withImages.isNotEmpty) const Divider(height: 22),
          for (final r in withImages)
            _kv(
              aiProviderLabel(r.provider),
              '${fmtCount(r.images)} images, ${fmtInr(r.costInr)}',
            ),
        ],
      ),
    );
  }

  static Widget _kv(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: muted),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.state});

  final AiProviderState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final remaining = s.remainingInr;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  aiProviderLabel(s.provider),
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: ink,
                  ),
                ),
              ),
              if (s.active) const AdminBadge('Active', good),
              if (s.active) const SizedBox(width: 6),
              AdminBadge(
                s.hasKey ? 'Key set' : 'No key',
                s.hasKey ? brand : muted,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (s.model.isNotEmpty) s.model,
              'Spent ${fmtUsd(s.spentAllTimeUsd)} so far',
              if (remaining != null) '${fmtInr(remaining)} left',
            ].join(' · '),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              height: 1.4,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}
