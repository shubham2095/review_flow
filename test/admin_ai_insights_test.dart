import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/admin_ai_models.dart';
import 'package:review_flow/models/admin_models.dart';
import 'package:review_flow/screens/admin_ai_insights_screen.dart';
import 'package:review_flow/screens/admin_companies_screen.dart';
import 'package:review_flow/services/api_service.dart';

import 'test_helpers.dart';

/// The shape of GET /admin/ai-insights (web repo, AiInsightsController).
Map<String, dynamic> _payload({double allTimeUsd = 12.5}) => {
  'range': '30d',
  'usd_to_inr': 88,
  'totals': {
    'range': {'usd': 8.1234, 'inr': 714.86},
    'today': {'usd': 0.2, 'inr': 17.6},
    'month_to_date': {'usd': 5.5, 'inr': 484},
    'all_time': {'usd': allTimeUsd, 'inr': allTimeUsd * 88},
  },
  'by_provider': [
    {
      'provider': 'gemini',
      'model': null,
      'calls': 1200,
      'input_tokens': 2500000,
      'output_tokens': 400000,
      'images': 30,
      'cost_usd': 6.5,
      'cost_inr': 572,
    },
    {
      'provider': 'openai',
      'calls': 1,
      'input_tokens': 0,
      'output_tokens': 0,
      'images': 0,
      'cost_usd': 0.0123,
      'cost_inr': 1.08,
    },
  ],
  'by_model': [
    {
      'provider': 'gemini',
      'model': 'gemini-3.6-flash',
      'calls': 1100,
      'input_tokens': 2000000,
      'output_tokens': 300000,
      'images': 0,
      'cost_usd': 4.0,
      'cost_inr': 352,
    },
  ],
  'images': {
    'count': 30,
    'calls': 30,
    'total': {'usd': 2.4, 'inr': 211.2},
    'avg_per_image': {'usd': 0.08, 'inr': 7.04},
    'by_provider': {
      'gemini': {
        'images': 30,
        'calls': 30,
        'cost_usd': 2.4,
        'cost_inr': 211.2,
        'per_image_usd': 0.08,
        'per_image_inr': 7.04,
      },
      'openai': {
        'images': 0,
        'calls': 0,
        'cost_usd': 0,
        'cost_inr': 0,
        'per_image_usd': 0,
        'per_image_inr': 0,
      },
    },
    'by_model': [],
  },
  'daily': [
    for (var i = 0; i < 30; i++)
      {
        'date': '2026-12-${(i + 1).toString().padLeft(2, '0')}',
        'cost_usd': i % 5 == 0 ? 0.5 : 0.1,
      },
  ],
  'active_provider': 'gemini',
  'providers': {
    'gemini': {
      'has_key': true,
      'model': 'gemini-3.6-flash',
      'active': true,
      'balance_usd': 50,
      'balance_inr': 4400,
      'spent_all_time_usd': 12.4,
      'remaining_usd': 37.6,
      'remaining_inr': 3308.8,
    },
    'openai': {
      'has_key': false,
      'model': 'gpt-4o-mini',
      'active': false,
      'balance_usd': null,
      'balance_inr': null,
      'spent_all_time_usd': 0.1,
      'remaining_usd': null,
      'remaining_inr': null,
    },
    'anthropic': {
      'has_key': true,
      'model': 'claude-opus-5',
      'active': false,
      'balance_usd': null,
      'balance_inr': null,
      'spent_all_time_usd': 0,
      'remaining_usd': null,
      'remaining_inr': null,
    },
  },
  'source': 'internal_ledger',
  'note': 'Estimated from this app\'s own per-call usage.',
};

void main() {
  group('formatting', () {
    test('rupees and dollars', () {
      expect(fmtInr(0), '₹0.00');
      expect(fmtInr(714.86), '₹714.86');
      expect(fmtInr(1234567.891), '₹1,234,567.89');
      expect(fmtUsd(8.1234), '\$8.12');
      expect(fmtUsd(0.2), '\$0.2000');
      expect(fmtUsd(1234.5), '\$1,234.50');
      expect(fmtUsd(0), '\$0.0000');
    });

    test('counts', () {
      expect(fmtCount(0), '0');
      expect(fmtCount(999), '999');
      expect(fmtCount(1000), '1,000');
      expect(fmtCount(2500000), '2,500,000');
    });

    test('bars as a share of the biggest', () {
      expect(barFractions([1, 2, 4]), [0.25, 0.5, 1.0]);
      expect(barFractions([0, 0]), [0.0, 0.0]);
      expect(barFractions([]), isEmpty);
    });

    test('provider names', () {
      expect(aiProviderLabel('gemini'), 'Gemini');
      expect(aiProviderLabel('openai'), 'OpenAI');
      expect(aiProviderLabel('anthropic'), 'Anthropic (Claude)');
      expect(aiProviderLabel('mistral'), 'Mistral');
      expect(aiProviderLabel(''), 'Unknown');
    });
  });

  group('the data', () {
    test('totals, tables, images, days and providers are read', () {
      final d = AdminAiInsights.fromJson(_payload());
      expect(d.rangeTotal.inr, 714.86);
      expect(d.today.usd, 0.2);
      expect(d.allTime.usd, 12.5);
      expect(d.hasSpend, isTrue);
      expect(d.byProvider, hasLength(2));
      expect(d.byProvider.first.provider, 'gemini');
      expect(d.byProvider.first.inputTokens, 2500000);
      expect(d.byProvider.last.model, '');
      expect(d.byModel.single.model, 'gemini-3.6-flash');
      expect(d.imageCount, 30);
      expect(d.imageAverage.inr, 7.04);
      expect(d.imageByProvider.map((r) => r.provider), ['gemini', 'openai']);
      expect(d.daily, hasLength(30));
      expect(d.providers, hasLength(3));
      final gemini = d.providers.firstWhere((p) => p.provider == 'gemini');
      expect(gemini.active, isTrue);
      expect(gemini.remainingInr, 3308.8);
      final openai = d.providers.firstWhere((p) => p.provider == 'openai');
      expect(openai.hasKey, isFalse);
      expect(openai.remainingInr, isNull);
      expect(d.note, contains('Estimated'));
    });

    test('no use yet', () {
      final d = AdminAiInsights.fromJson(_payload(allTimeUsd: 0));
      expect(d.hasSpend, isFalse);
    });

    test('an empty answer reads without failing', () {
      final d = AdminAiInsights.fromJson({});
      expect(d.range, '30d');
      expect(d.byProvider, isEmpty);
      expect(d.providers, isEmpty);
      expect(d.hasSpend, isFalse);
    });
  });

  group('service paths', () {
    test('the calls go to the routes the server has', () {
      final source = File('lib/services/admin_service.dart').readAsStringSync();
      expect(source, contains("'/admin/ai-insights?range=\$range'"));
      expect(source, contains("'/admin/companies/\$id/reset-locations'"));
    });
  });

  group('AdminAiInsightsScreen', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      Future<AdminAiInsights> Function(String)? load,
      Size size = const Size(420, 2400),
      double textScale = 1,
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final asked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: AdminAiInsightsScreen(
            load:
                load ??
                (range) async {
                  asked.add(range);
                  return AdminAiInsights.fromJson(_payload());
                },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return asked;
    }

    testWidgets('shows the totals in rupees with dollars underneath', (
      tester,
    ) async {
      final asked = await pump(tester);
      expect(asked, ['30d']);
      expect(find.text('Last 30 days'), findsWidgets);
      expect(find.text('₹714.86'), findsOneWidget);
      expect(find.text('\$8.12'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('This month'), findsWidgets);
      expect(find.text('All time'), findsWidgets);
      expect(find.text('₹1,100.00'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('provider and model tables, images and provider state', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('By provider'), findsOneWidget);
      expect(find.text('Gemini'), findsWidgets);
      expect(find.textContaining('1,200 calls'), findsOneWidget);
      expect(find.text('By model'), findsOneWidget);
      expect(find.text('gemini-3.6-flash'), findsWidgets);
      expect(find.text('Images'), findsOneWidget);
      expect(find.text('Average per image'), findsOneWidget);
      expect(find.text('₹7.04'), findsOneWidget);
      expect(find.text('Providers'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('KEY SET'), findsNWidgets(2));
      expect(find.text('NO KEY'), findsOneWidget);
      expect(find.textContaining('₹3,308.80 left'), findsOneWidget);
      expect(find.textContaining('Estimated from this app'), findsOneWidget);
    });

    testWidgets('choosing another range asks the server for it', (
      tester,
    ) async {
      final asked = await pump(tester);
      await tester.tap(find.text('This month').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(asked, ['30d', 'mtd']);
    });

    testWidgets('nothing spent yet says so', (tester) async {
      await pump(
        tester,
        load: (_) async => AdminAiInsights.fromJson(_payload(allTimeUsd: 0)),
      );
      expect(find.text('No AI use recorded yet'), findsOneWidget);
      expect(find.text('By provider'), findsNothing);
      expect(find.text('Providers'), findsOneWidget);
    });

    testWidgets('a failed load shows why and can be retried', (tester) async {
      var tries = 0;
      await pump(
        tester,
        load: (_) async {
          tries++;
          if (tries == 1) throw ApiException('Server is busy.');
          return AdminAiInsights.fromJson(_payload());
        },
      );
      expect(find.text('Could not load AI insights'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('₹714.86'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await pump(tester, size: const Size(360, 640), textScale: 1.5);
      expectNoRealErrors(tester);
    });
  });

  group('company details', () {
    final company = AdminCompany(
      id: 'c1',
      name: 'Acme Dental',
      status: 'active',
      usersCount: 2,
      ownerName: 'Asha',
      ownerEmail: 'asha@example.com',
      agentsUsed: 0,
    );

    testWidgets('has Reset locations, which closes the sheet with reset', (
      tester,
    ) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showModalBottomSheet<String>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => CompanyDetailsSheet(company: company),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Reset locations'), findsOneWidget);
      await tester.tap(find.text('Reset locations'));
      await tester.pumpAndSettle();
      expect(result, 'reset');
    });
  });
}
