import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/auto_plan_sheet.dart';
import 'package:review_flow/screens/gbp_locations_screen.dart';
import 'package:review_flow/screens/insights_screen.dart';
import 'package:review_flow/services/gbp_service.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/widgets/review_trends_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

Map<String, dynamic> _charts({bool empty = false}) => {
  'trend_labels': ['Jul', 'Aug', 'Sep'],
  'trend_avg': empty ? [null, null, null] : [4.5, null, 3.8],
  'trend_resp': empty ? [null, null, null] : [1.2, null, 0.5],
  'trend_count': empty ? [0, 0, 0] : [4, 0, 2],
  'breakdown': {
    '1': [0, 0, 1],
    '2': [0, 0, 0],
    '3': [0, 0, 0],
    '4': [2, 0, 1],
    '5': [2, 0, 0],
  },
  'avg_response': empty ? 0 : 0.9,
};

InsightsData _insights({int conversations = 5, int bookings = 2}) =>
    InsightsData.fromJson({
      'connected': true,
      'days': 30,
      'metrics': {
        'impressions': 1200,
        'CALL_CLICKS': 40,
        'WEBSITE_CLICKS': 25,
        'BUSINESS_DIRECTION_REQUESTS': 12,
        'BUSINESS_CONVERSATIONS': conversations,
        'BUSINESS_BOOKINGS': bookings,
      },
      'series': [
        {'date': '2026-12-01', 'value': 3},
        {'date': '2026-12-02', 'value': 5},
      ],
      'location': {'name': 'Smile Dental'},
    });

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LocationStore.selectedId.value = null);

  group('review trends data', () {
    test('the last months are read from the overview charts', () {
      final o = GbpOverview.fromJson({
        'stats': <String, dynamic>{},
        'summary': <String, dynamic>{},
        'charts': _charts(),
      });
      final t = o.trends;
      expect(t.labels, ['Jul', 'Aug', 'Sep']);
      expect(t.avgRating, [4.5, null, 3.8]);
      expect(t.responseDays, [1.2, null, 0.5]);
      expect(t.totalReviews, 6);
      expect(t.maxMonthly, 4);
      expect(t.avgResponseDays, 0.9);
      expect(t.hasData, isTrue);
      expect(t.breakdown[4], [2, 0, 1]);
    });

    test('no charts, or months without reviews, mean nothing to draw', () {
      final none = GbpOverview.fromJson({
        'stats': <String, dynamic>{},
        'summary': <String, dynamic>{},
      });
      expect(none.trends.hasData, isFalse);
      expect(ReviewTrends.fromJson(_charts(empty: true)).hasData, isFalse);
    });

    test('a screen reader hears the months, and gaps are said', () {
      final t = ReviewTrends.fromJson(_charts());
      expect(
        t.describe(t.avgRating, 'out of 5'),
        'Jul 4.5 out of 5, Aug no data, Sep 3.8 out of 5',
      );
      expect(t.countsText, 'Jul 4, Aug 0, Sep 2');
    });
  });

  group('the trends card', () {
    Future<void> open(WidgetTester tester, {double scale = 1}) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReviewTrendsCard(
                trends: ReviewTrends.fromJson(_charts()),
                averageRating: 4.2,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the three charts with their numbers', (tester) async {
      await open(tester);
      expect(find.text('Review trends'), findsOneWidget);
      expect(find.text('Average rating'), findsOneWidget);
      expect(find.text('4.2'), findsOneWidget);
      expect(find.text('Reviews by stars'), findsOneWidget);
      expect(find.text('Time to reply'), findsOneWidget);
      expect(find.text('0.9'), findsOneWidget);
      expect(find.text('5 star'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await open(tester, scale: 1.5);
      expectNoRealErrors(tester);
    });
  });

  group('insights period', () {
    test('the last N days, or a chosen range, with the location', () {
      expect(GbpService.insightsPeriodQuery(days: 30), 'days=30');
      expect(
        GbpService.insightsPeriodQuery(
          days: 30,
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 9),
          locationId: 'l1',
        ),
        'start=2026-12-01&end=2026-12-09&location=l1',
      );
      expect(
        GbpService.insightsPeriodQuery(
          days: 7,
          start: DateTime(2026, 3, 5),
          end: DateTime(2026, 3, 5),
        ),
        'start=2026-03-05&end=2026-03-05',
      );
    });

    test('the period is named in words', () {
      expect(insightsPeriodLabel(30, null), 'last 30 days');
      expect(
        insightsPeriodLabel(
          30,
          DateTimeRange(
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 9),
          ),
        ),
        '1 Dec 2026 to 9 Dec 2026',
      );
      expect(
        insightsPeriodLabel(
          30,
          DateTimeRange(
            start: DateTime(2026, 12, 9),
            end: DateTime(2026, 12, 9),
          ),
        ),
        '9 Dec 2026',
      );
    });

    test('messages and bookings are read', () {
      final d = _insights();
      expect(d.conversations, 5);
      expect(d.bookings, 2);
    });
  });

  group('the insights screen', () {
    Future<
      ({
        List<List<Object?>> loads,
        List<List<Object?>> exports,
        List<Object?> pickerSeen,
      })
    >
    open(WidgetTester tester, {DateTimeRange? pick}) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final loads = <List<Object?>>[];
      final exports = <List<Object?>>[];
      final seen = <Object?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: InsightsScreen(
            onNavigate: (_) {},
            load: (days, start, end, loc) async {
              loads.add([days, start, end, loc]);
              return _insights();
            },
            export: (days, start, end, loc) async {
              exports.add([days, start, end, loc]);
            },
            pickRange: (current) async {
              seen.add(current);
              return pick;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      return (loads: loads, exports: exports, pickerSeen: seen);
    }

    testWidgets('shows messages and bookings besides the other four', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Messages'), findsOneWidget);
      expect(find.text('Bookings'), findsOneWidget);
      expect(find.text('Total views'), findsOneWidget);
      expect(find.text('Customer actions, last 30 days'), findsOneWidget);
    });

    testWidgets('Custom opens the picker and loads those days', (tester) async {
      final range = DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 9),
      );
      final r = await open(tester, pick: range);
      await tester.tap(find.text('Custom'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(r.loads.last[1], range.start);
      expect(r.loads.last[2], range.end);
      expect(find.text('1 Dec 2026 to 9 Dec 2026'), findsWidgets);
      expect(
        find.text('Customer actions, 1 Dec 2026 to 9 Dec 2026'),
        findsOneWidget,
      );
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final r = await open(tester);
      final before = r.loads.length;
      await tester.tap(find.text('Custom'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(r.loads.length, before);
      expect(find.text('Customer actions, last 30 days'), findsOneWidget);
    });

    testWidgets('the CSV follows the chosen days, and 7 days goes back', (
      tester,
    ) async {
      final range = DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 9),
      );
      final r = await open(tester, pick: range);
      await tester.tap(find.text('Custom'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.ensureVisible(find.text('Export CSV'));
      await tester.tap(find.text('Export CSV'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(r.exports.single[1], range.start);
      expect(r.exports.single[2], range.end);
      await tester.ensureVisible(find.text('7 days'));
      await tester.tap(find.text('7 days'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(r.loads.last[0], 7);
      expect(r.loads.last[1], isNull);
      expect(find.text('Customer actions, last 7 days'), findsOneWidget);
    });
  });

  group('the AI content plan', () {
    testWidgets('sends the chosen goal, and none for "smart mix"', (
      tester,
    ) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sent = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutoPlanSheet(
              locationId: 'l1',
              plan:
                  ({
                    String? locationId,
                    required int count,
                    required int cadenceDays,
                    required bool withImages,
                    String? theme,
                  }) async {
                    sent.add(theme);
                    return (created: count, message: 'Done', credits: 1);
                  },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Generate plan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(sent, ['']);
    });

    testWidgets('a goal picked from the list goes along', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sent = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutoPlanSheet(
              locationId: null,
              plan:
                  ({
                    String? locationId,
                    required int count,
                    required int cadenceDays,
                    required bool withImages,
                    String? theme,
                  }) async {
                    sent.add(theme);
                    return (created: count, message: 'Done', credits: 1);
                  },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Auto (smart mix)'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Promotion / Offer').last);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Generate plan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(sent, ['PROMO']);
    });
  });

  group('removing a location for good', () {
    GbpOverview overview({int others = 1}) => GbpOverview.fromJson({
      'max_locations': 10,
      'slots_used': 1,
      'slots_connected': 1,
      'locations': [
        {
          'id': 'l1',
          'name': 'Main branch',
          'address': 'MG Road',
          'total_reviews': 12,
          'connected': true,
          'slot_no': 1,
          'locked': false,
        },
      ],
      'hidden_locations': [
        for (var i = 0; i < others; i++)
          {
            'id': 'o$i',
            'name': i == 0 ? 'Noida branch' : 'Branch $i',
            'review_count': 3,
            'connected': false,
            'can_connect': true,
            'locked': true,
          },
      ],
      'stats': <String, dynamic>{},
      'summary': <String, dynamic>{},
    });

    Future<({List<String> removed, List<Uri> opened})> open(
      WidgetTester tester, {
      int others = 1,
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final removed = <String>[];
      final opened = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          home: GbpLocationsScreen(
            load: () async => overview(others: others),
            actions: LocationActions(
              remove: (id) async {
                removed.add(id);
                return 'Location removed.';
              },
              openUrl: (u) async {
                opened.add(u);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return (removed: removed, opened: opened);
    }

    testWidgets('a location that is not connected can be removed too', (
      tester,
    ) async {
      final r = await open(tester);
      debugPrint(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '),
      );
      await tester.tap(find.byTooltip('More for Noida branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove permanently'));
      await tester.pumpAndSettle();
      expect(find.text('Remove Noida branch?'), findsOneWidget);
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      expect(r.removed, isEmpty);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(r.removed, ['o0']);
    });

    testWidgets('Cancel keeps it', (tester) async {
      final r = await open(tester);
      await tester.tap(find.byTooltip('More for Main branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove permanently'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(r.removed, isEmpty);
    });

    testWidgets('View on Google searches the name and address', (tester) async {
      final r = await open(tester);
      await tester.tap(find.byTooltip('More for Main branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View on Google'));
      await tester.pumpAndSettle();
      expect(r.opened.single.host, 'www.google.com');
      expect(r.opened.single.queryParameters['q'], 'Main branch, MG Road');
    });

    testWidgets('a long list can be searched', (tester) async {
      await open(tester, others: 6);
      expect(find.text('Search locations'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'noida');
      await tester.pump();
      expect(find.text('Noida branch'), findsOneWidget);
      expect(find.text('Branch 3'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(find.textContaining('No locations match'), findsOneWidget);
    });

    testWidgets('a short list has no search box', (tester) async {
      await open(tester);
      expect(find.text('Search locations'), findsNothing);
    });
  });
}
