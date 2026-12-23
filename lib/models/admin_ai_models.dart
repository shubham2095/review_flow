import 'gbp_models.dart' show asDouble, asInt, asMap, asMaps, asStr;

/// An amount in both currencies, as the server prices it.
class AiMoney {
  const AiMoney({this.usd = 0, this.inr = 0});

  factory AiMoney.fromJson(dynamic j) {
    final m = asMap(j);
    return AiMoney(usd: asDouble(m['usd']), inr: asDouble(m['inr']));
  }

  final double usd;
  final double inr;
}

/// One provider or one model in the spend tables.
class AiSpendRow {
  const AiSpendRow({
    required this.provider,
    required this.calls,
    required this.costUsd,
    required this.costInr,
    this.model = '',
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.images = 0,
  });

  factory AiSpendRow.fromJson(Map<String, dynamic> j) => AiSpendRow(
    provider: asStr(j['provider']),
    model: asStr(j['model']),
    calls: asInt(j['calls']),
    inputTokens: asInt(j['input_tokens']),
    outputTokens: asInt(j['output_tokens']),
    images: asInt(j['images']),
    costUsd: asDouble(j['cost_usd']),
    costInr: asDouble(j['cost_inr']),
  );

  final String provider;
  final String model;
  final int calls;
  final int inputTokens;
  final int outputTokens;
  final int images;
  final double costUsd;
  final double costInr;
}

/// A day on the 30-day chart.
class AiDay {
  const AiDay(this.date, this.costUsd);

  final String date;
  final double costUsd;
}

/// Where one AI provider stands: key set, model, balance left.
class AiProviderState {
  const AiProviderState({
    required this.provider,
    required this.hasKey,
    required this.active,
    this.model = '',
    this.spentAllTimeUsd = 0,
    this.remainingInr,
  });

  factory AiProviderState.fromJson(String provider, Map<String, dynamic> j) =>
      AiProviderState(
        provider: provider,
        hasKey: j['has_key'] == true,
        active: j['active'] == true,
        model: asStr(j['model']),
        spentAllTimeUsd: asDouble(j['spent_all_time_usd']),
        remainingInr: j['remaining_inr'] == null
            ? null
            : asDouble(j['remaining_inr']),
      );

  final String provider;
  final bool hasKey;
  final bool active;
  final String model;
  final double spentAllTimeUsd;

  /// Null when no balance was entered for this provider.
  final double? remainingInr;
}

/// GET /admin/ai-insights: what the AI providers have cost, from Eydia's own
/// per-call ledger (an estimate, not a bill).
class AdminAiInsights {
  const AdminAiInsights({
    required this.range,
    required this.usdToInr,
    required this.rangeTotal,
    required this.today,
    required this.monthToDate,
    required this.allTime,
    required this.byProvider,
    required this.byModel,
    required this.imageCount,
    required this.imageCalls,
    required this.imageTotal,
    required this.imageAverage,
    required this.imageByProvider,
    required this.daily,
    required this.providers,
    required this.note,
  });

  factory AdminAiInsights.fromJson(Map<String, dynamic> j) {
    final totals = asMap(j['totals']);
    final images = asMap(j['images']);
    final byProvider = asMap(images['by_provider']);
    final providers = asMap(j['providers']);
    return AdminAiInsights(
      range: asStr(j['range']).isEmpty ? '30d' : asStr(j['range']),
      usdToInr: asDouble(j['usd_to_inr']),
      rangeTotal: AiMoney.fromJson(totals['range']),
      today: AiMoney.fromJson(totals['today']),
      monthToDate: AiMoney.fromJson(totals['month_to_date']),
      allTime: AiMoney.fromJson(totals['all_time']),
      byProvider: asMaps(j['by_provider']).map(AiSpendRow.fromJson).toList(),
      byModel: asMaps(j['by_model']).map(AiSpendRow.fromJson).toList(),
      imageCount: asInt(images['count']),
      imageCalls: asInt(images['calls']),
      imageTotal: AiMoney.fromJson(images['total']),
      imageAverage: AiMoney.fromJson(images['avg_per_image']),
      imageByProvider: [
        for (final e in byProvider.entries)
          if (e.value is Map<String, dynamic>)
            AiSpendRow(
              provider: e.key,
              calls: asInt((e.value as Map)['calls']),
              images: asInt((e.value as Map)['images']),
              costUsd: asDouble((e.value as Map)['cost_usd']),
              costInr: asDouble((e.value as Map)['cost_inr']),
            ),
      ],
      daily: asMaps(
        j['daily'],
      ).map((d) => AiDay(asStr(d['date']), asDouble(d['cost_usd']))).toList(),
      providers: [
        for (final e in providers.entries)
          if (e.value is Map<String, dynamic>)
            AiProviderState.fromJson(e.key, e.value as Map<String, dynamic>),
      ],
      note: asStr(j['note']),
    );
  }

  final String range;
  final double usdToInr;
  final AiMoney rangeTotal;
  final AiMoney today;
  final AiMoney monthToDate;
  final AiMoney allTime;
  final List<AiSpendRow> byProvider;
  final List<AiSpendRow> byModel;
  final int imageCount;
  final int imageCalls;
  final AiMoney imageTotal;
  final AiMoney imageAverage;
  final List<AiSpendRow> imageByProvider;
  final List<AiDay> daily;
  final List<AiProviderState> providers;

  /// The server's own caveat about where the numbers come from.
  final String note;

  bool get hasSpend => allTime.usd > 0;
}

/// The date ranges the server understands, with the words for the chips.
const kAiRanges = [
  ('7d', '7 days'),
  ('30d', '30 days'),
  ('mtd', 'This month'),
  ('all', 'All time'),
];

/// "Gemini", "OpenAI", "Anthropic": the provider's name for people.
String aiProviderLabel(String provider) => switch (provider.toLowerCase()) {
  'gemini' => 'Gemini',
  'openai' => 'OpenAI',
  'anthropic' => 'Anthropic (Claude)',
  '' => 'Unknown',
  final p => p[0].toUpperCase() + p.substring(1),
};

/// Rupees as "₹1,234.56".
String fmtInr(double v) => '₹${_grouped(v, 2)}';

/// Dollars as "$1,234.56"; small amounts keep 4 decimals so they do not show
/// as $0.00.
String fmtUsd(double v) => '\$${_grouped(v, v.abs() >= 1 ? 2 : 4)}';

/// A whole number with thousands separators.
String fmtCount(int v) => _grouped(v.toDouble(), 0);

String _grouped(double v, int decimals) {
  final fixed = v.abs().toStringAsFixed(decimals);
  final dot = fixed.indexOf('.');
  final whole = dot < 0 ? fixed : fixed.substring(0, dot);
  final frac = dot < 0 ? '' : fixed.substring(dot);
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  final sign = v < 0 && double.parse(fixed) != 0 ? '-' : '';
  return '$sign$buf$frac';
}

/// Each value as a share of the biggest one, 0 to 1, for bar heights or widths.
List<double> barFractions(List<double> values) {
  final max = values.fold<double>(0, (m, v) => v > m ? v : m);
  if (max <= 0) return List.filled(values.length, 0);
  return [for (final v in values) (v / max).clamp(0.0, 1.0)];
}
