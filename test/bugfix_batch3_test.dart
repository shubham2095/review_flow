import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/ai_media_models.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/ai_studio_screen.dart';
import 'package:review_flow/screens/automation_screen.dart';
import 'package:review_flow/screens/insights_screen.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

void _view(WidgetTester tester, {double width = 420}) {
  ignoreFontErrors();
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AutomationData _auto({required bool hasLocation}) => AutomationData.fromJson({
  'automation': {
    'auto_review_replies': false,
    'auto_posts': false,
    'auto_photos': false,
    'qr_review_assist': false,
    'reply_tone': 'Friendly',
    'post_frequency_days': 3,
    'post_queue_target': 4,
    'posts_per_week': 2,
    'last_run_at': null,
  },
  'business': 'Shop',
  'has_location': hasLocation,
  'brand': <String, dynamic>{},
  'review_url': 'https://g.page/r/abc',
  'assist_url': null,
  'assist_url_preview': 'https://eydia.in/review/shop',
});

InsightsData _insights(String place) => InsightsData.fromJson({
  'connected': true,
  'days': 30,
  'metrics': {
    'impressions': 1200,
    'CALL_CLICKS': 40,
    'WEBSITE_CLICKS': 25,
    'BUSINESS_DIRECTION_REQUESTS': 12,
    'BUSINESS_CONVERSATIONS': 5,
    'BUSINESS_BOOKINGS': 2,
  },
  'series': [
    {'date': '2026-12-01', 'value': 3},
    {'date': '2026-12-02', 'value': 5},
  ],
  'location': {'name': place},
});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationStore.selectedId.value = null;
  });
  tearDown(() => LocationStore.selectedId.value = null);

  group('bug 12: a late answer for the old location is ignored', () {
    testWidgets('Automation', (tester) async {
      _view(tester);
      final pending = <String?, Completer<AutomationData>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationScreen(
              load: (loc) {
                final c = Completer<AutomationData>();
                pending[loc] = c;
                return c.future;
              },
              save: (body, loc) async => _auto(hasLocation: true),
            ),
          ),
        ),
      );
      await tester.pump();
      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      // The new location answers first, the old one arrives late.
      pending['loc-b']!.complete(_auto(hasLocation: true));
      await tester.pump(const Duration(milliseconds: 600));
      pending[null]!.complete(_auto(hasLocation: false));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('Connect Google and import'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Automation: an old error does not replace the new data', (
      tester,
    ) async {
      _view(tester);
      final pending = <String?, Completer<AutomationData>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationScreen(
              load: (loc) {
                final c = Completer<AutomationData>();
                pending[loc] = c;
                return c.future;
              },
              save: (body, loc) async => _auto(hasLocation: true),
            ),
          ),
        ),
      );
      await tester.pump();
      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      pending['loc-b']!.complete(_auto(hasLocation: false));
      await tester.pump(const Duration(milliseconds: 600));
      pending[null]!.completeError(Exception('old failed'));
      await tester.pump(const Duration(milliseconds: 600));
      // The new location's page (no Google location yet) is still shown.
      expect(find.textContaining('Connect Google and import'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Insights', (tester) async {
      _view(tester);
      final pending = <String?, Completer<InsightsData>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: InsightsScreen(
            onNavigate: (_) {},
            load: (days, start, end, loc) {
              final c = Completer<InsightsData>();
              pending[loc] = c;
              return c.future;
            },
          ),
        ),
      );
      await tester.pump();
      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      pending['loc-b']!.complete(_insights('New Dental'));
      await tester.pump(const Duration(milliseconds: 800));
      pending[null]!.complete(_insights('Old Dental'));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('New Dental'), findsOneWidget);
      expect(find.text('Old Dental'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('AI Studio', (tester) async {
      // (The test font is wider than the real one: a wide view avoids a false overflow.)
      _view(tester, width: 900);
      final pending = <String?, Completer<List<AiMedia>>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiStudioScreen(
              list: ({String? locationId}) {
                final c = Completer<List<AiMedia>>();
                pending[locationId] = c;
                return c.future;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      LocationStore.selectedId.value = 'loc-b';
      await tester.pump();
      pending['loc-b']!.complete([
        const AiMedia(id: '2', prompt: 'Picture for B'),
      ]);
      await tester.pump(const Duration(milliseconds: 800));
      pending[null]!.complete([
        const AiMedia(id: '1', prompt: 'Picture for the old one'),
      ]);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.textContaining('Picture for B'), findsWidgets);
      expect(find.textContaining('Picture for the old one'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
