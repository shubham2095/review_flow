import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/gbp_locations_screen.dart';
import 'package:review_flow/services/api_service.dart';
import 'package:review_flow/services/location_slots.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/widgets/website_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

GbpOverview _overview({
  int? max = 2,
  int used = 1,
  List<Map<String, dynamic>>? connected,
  List<Map<String, dynamic>>? other,
}) => GbpOverview.fromJson({
  'max_locations': max,
  'slots_used': used,
  'slots_connected': used,
  'slots_available': max == null ? null : max - used,
  'locations':
      connected ??
      [
        {
          'id': 'l1',
          'name': 'Main branch',
          'address': 'MG Road',
          'total_reviews': 12,
          'connected': true,
          'slot_no': 1,
          'can_connect': true,
          'locked': false,
        },
      ],
  'hidden_locations':
      other ??
      [
        {
          'id': 'l2',
          'name': 'Second branch',
          'review_count': 3,
          'connected': false,
          'reserved': false,
          'can_connect': true,
          'locked': true,
        },
      ],
  'stats': <String, dynamic>{},
  'summary': <String, dynamic>{},
});

class _Calls {
  final connects = <String>[];
  final disconnects = <String>[];
  final keeps = <String>[];
  var googleOff = 0;
  var loads = 0;
  Object? connectError;
  GbpOverview overview = _overview();

  Future<GbpOverview> load() async {
    loads++;
    return overview;
  }

  LocationActions get actions => LocationActions(
    connect: (id) async {
      connects.add(id);
      final e = connectError;
      if (e != null) throw e;
      return 'Second branch connected.';
    },
    disconnect: (id) async {
      disconnects.add(id);
      return 'Main branch disconnected.';
    },
    keepOnly: (id) async {
      keeps.add(id);
      return 'Showing only Main branch. Other locations removed.';
    },
    disconnectGoogle: () async {
      googleOff++;
      return 'Google Business Profile disconnected.';
    },
  );
}

Future<void> _open(
  WidgetTester tester,
  _Calls calls, {
  Size size = const Size(420, 1400),
  double textScale = 1,
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: GbpLocationsScreen(load: calls.load, actions: calls.actions),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(LocationStore.clear);

  group('slot wording', () {
    test('used of limit, and no limit', () {
      expect(slotSummary(_overview()), '1 of 2 location slots used');
      expect(
        slotSummary(_overview(max: 1, used: 1)),
        '1 of 1 location slot used',
      );
      expect(
        slotSummary(_overview(max: null)),
        'Your plan has no limit on locations.',
      );
    });

    test('how full', () {
      expect(slotFraction(_overview()), 0.5);
      expect(slotFraction(_overview(max: 1, used: 1)), 1.0);
      expect(slotFraction(_overview(max: null)), isNull);
      expect(slotFraction(_overview(max: 0, used: 0)), isNull);
    });

    test('full only on a plan with a limit', () {
      expect(slotsFull(_overview()), isFalse);
      expect(slotsFull(_overview(max: 1, used: 1)), isTrue);
      expect(slotsFull(_overview(max: null)), isFalse);
    });

    test('why a location cannot be connected', () {
      final full = _overview(
        max: 1,
        used: 1,
        other: [
          {'id': 'l2', 'name': 'B', 'connected': false, 'can_connect': false},
        ],
      );
      expect(
        connectBlockedReason(full.hiddenLocations.single, full),
        contains('No free slot'),
      );
      final open = _overview();
      expect(connectBlockedReason(open.hiddenLocations.single, open), isNull);
    });

    test('the iPhone never hears "upgrade"', () {
      final limit = ApiException(
        'Location limit reached — upgrade your plan to connect more locations.',
        statusCode: 422,
        code: 'limit_reached',
      );
      expect(
        connectRefusedMessage(limit, ios: true),
        'All the location slots on your plan are in use.',
      );
      expect(connectRefusedMessage(limit, ios: false), limit.message);
      final other = ApiException('Server is busy.', statusCode: 503);
      expect(connectRefusedMessage(other, ios: true), 'Server is busy.');
    });

    test('the confirm words', () {
      expect(confirmWordMatches('remove', kConfirmRemoveOthers), isTrue);
      expect(confirmWordMatches(' REMOVE ', kConfirmRemoveOthers), isTrue);
      expect(confirmWordMatches('remov', kConfirmRemoveOthers), isFalse);
      expect(confirmWordMatches('', kConfirmDisconnectGoogle), isFalse);
    });
  });

  group('service paths', () {
    final source = File('lib/services/gbp_service.dart').readAsStringSync();

    test('the calls go to the routes the server has', () {
      expect(source, contains("'/gbp/locations/\$id/connect'"));
      expect(source, contains("'/gbp/locations/\$id/disconnect'"));
      expect(source, contains("'/gbp/locations/\$id/only'"));
      expect(source, contains("_api.delete('/gbp/connection')"));
      expect(source, contains("'/gbp/site\$q'"));
      expect(source, contains("'/gbp/site/generate\$q'"));
    });
  });

  test('a website is read from the server', () {
    final s = BusinessSite.fromJson({
      'id': 's1',
      'slug': 'main',
      'title': 'Main branch',
      'status': 'published',
      'url': 'https://eydia.in/s/main',
      'published_at': '2026-12-20T10:00:00+00:00',
    });
    expect(s.url, 'https://eydia.in/s/main');
    expect(s.hasUrl, isTrue);
    expect(s.publishedAt, isNotNull);
    expect(const BusinessSite(id: 'x', url: '').hasUrl, isFalse);
  });

  group('GbpLocationsScreen', () {
    testWidgets('shows the slots, connected and not connected', (tester) async {
      await _open(tester, _Calls());
      expect(find.text('1 of 2 location slots used'), findsOneWidget);
      expect(find.text('Connected (1)'), findsOneWidget);
      expect(find.text('Not connected (1)'), findsOneWidget);
      expect(find.text('Main branch'), findsOneWidget);
      expect(find.text('Second branch'), findsOneWidget);
      expect(find.text('Slot 1'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
      expect(find.text('Disconnect'), findsOneWidget);
      expect(find.text('Disconnect Google'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('connecting says what happened and reloads', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await tester.tap(find.text('Connect'));
      await _settle(tester);
      expect(calls.connects, ['l2']);
      expect(find.text('Second branch connected.'), findsOneWidget);
      expect(calls.loads, 2);
    });

    testWidgets('a refused connect shows the server sentence (Android)', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final calls = _Calls()
          ..connectError = ApiException(
            'Location limit reached — upgrade your plan to connect more locations.',
            statusCode: 422,
            code: 'limit_reached',
          );
        await _open(tester, calls);
        await tester.tap(find.text('Connect'));
        await _settle(tester);
        expect(find.textContaining('upgrade your plan'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a refused connect on iPhone does not say upgrade', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final calls = _Calls()
          ..connectError = ApiException(
            'Location limit reached — upgrade your plan to connect more locations.',
            statusCode: 422,
            code: 'limit_reached',
          );
        await _open(tester, calls);
        await tester.tap(find.text('Connect'));
        await _settle(tester);
        expect(find.textContaining('upgrade'), findsNothing);
        expect(
          find.text('All the location slots on your plan are in use.'),
          findsOneWidget,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('disconnect asks first, and says nothing is deleted', (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls);
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(find.text('Disconnect Main branch?'), findsOneWidget);
      expect(find.textContaining('Nothing is deleted'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls.disconnects, isEmpty);

      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
      await _settle(tester);
      expect(calls.disconnects, ['l1']);
    });

    testWidgets('keep only needs the word REMOVE, and names the damage', (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls);
      await tester.tap(find.byTooltip('More for Main branch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep only this location'));
      await tester.pumpAndSettle();

      expect(find.text('Keep only Main branch?'), findsOneWidget);
      expect(
        find.textContaining('permanently removes the other 1 location'),
        findsOneWidget,
      );
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      FilledButton action() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Remove the others'),
      );
      expect(action().onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'remov');
      await tester.pump();
      expect(action().onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'remove');
      await tester.pump();
      expect(action().onPressed, isNotNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Remove the others'));
      await _settle(tester);
      expect(calls.keeps, ['l1']);
    });

    testWidgets('keep only is not offered with one location', (tester) async {
      final calls = _Calls()..overview = _overview(other: []);
      await _open(tester, calls);
      await tester.tap(find.byTooltip('More for Main branch'));
      await tester.pumpAndSettle();
      expect(find.text('Keep only this location'), findsNothing);
      expect(find.text('Remove permanently'), findsOneWidget);
      expect(find.text('Not connected (0)'), findsNothing);
    });

    testWidgets('disconnecting Google needs the word DISCONNECT', (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls);
      await tester.ensureVisible(find.text('Disconnect Google'));
      await tester.tap(find.text('Disconnect Google'));
      await tester.pumpAndSettle();
      expect(find.text('Disconnect Google?'), findsOneWidget);
      expect(
        find.textContaining('Your listings on Google are not touched'),
        findsWidgets,
      );

      await tester.enterText(find.byType(TextField), 'DISCONNECT');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Disconnect Google'));
      await _settle(tester);
      expect(calls.googleOff, 1);
    });

    testWidgets('full slots: Android offers the website, the connect is off', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final calls = _Calls()
          ..overview = _overview(
            max: 1,
            used: 1,
            other: [
              {
                'id': 'l2',
                'name': 'Second branch',
                'connected': false,
                'can_connect': false,
              },
            ],
          );
        await _open(tester, calls);
        expect(
          find.text('All the slots on your plan are in use.'),
          findsOneWidget,
        );
        expect(find.text('Get more locations on the website'), findsOneWidget);
        expect(find.textContaining('No free slot'), findsOneWidget);
        final connect = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Connect'),
        );
        expect(connect.onPressed, isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('full slots on iPhone: no way to buy', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final calls = _Calls()
          ..overview = _overview(
            max: 1,
            used: 1,
            other: [
              {
                'id': 'l2',
                'name': 'Second branch',
                'connected': false,
                'can_connect': false,
              },
            ],
          );
        await _open(tester, calls);
        expect(
          find.text('All the slots on your plan are in use.'),
          findsOneWidget,
        );
        expect(find.textContaining('website'), findsNothing);
        expect(find.textContaining('upgrade'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a reserved slot is shown on the location', (tester) async {
      final calls = _Calls()
        ..overview = _overview(
          other: [
            {
              'id': 'l2',
              'name': 'Second branch',
              'connected': false,
              'reserved': true,
              'slot_no': 2,
              'can_connect': true,
            },
          ],
        );
      await _open(tester, calls);
      expect(find.text('Slot 2 reserved'), findsOneWidget);
    });

    testWidgets('a plan with no limit', (tester) async {
      final calls = _Calls()..overview = _overview(max: null);
      await _open(tester, calls);
      expect(find.text('Your plan has no limit on locations.'), findsOneWidget);
    });

    testWidgets('a load that fails can be retried', (tester) async {
      ignoreFontErrors();
      var tries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GbpLocationsScreen(
            load: () async {
              tries++;
              if (tries == 1) throw ApiException('Server is busy.');
              return _overview();
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Could not load your locations'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Main branch'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await _open(tester, _Calls(), size: const Size(360, 640), textScale: 1.5);
      expectNoRealErrors(tester);
    });
  });

  group('WebsiteCard', () {
    BusinessSite site() => const BusinessSite(
      id: 's1',
      title: 'Main branch',
      url: 'https://eydia.in/s/main',
      status: 'published',
    );

    Future<void> pump(
      WidgetTester tester, {
      Future<BusinessSite?> Function(String?)? load,
      Future<BusinessSite> Function(String?)? generate,
      Future<bool> Function(Uri)? open,
      double textScale = 1,
      Size size = const Size(420, 900),
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: WebsiteCard(
                locationId: 'l1',
                load: load ?? (_) async => null,
                generate: generate,
                open: open,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('no site yet: offers to create one', (tester) async {
      await pump(tester);
      expect(find.text('Your website'), findsOneWidget);
      expect(find.text('Create my website'), findsOneWidget);
      expect(find.textContaining('free one-page website'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
    });

    testWidgets('creating it shows the link and says it is live', (
      tester,
    ) async {
      String? asked;
      await pump(
        tester,
        generate: (id) async {
          asked = id;
          return site();
        },
      );
      await tester.tap(find.text('Create my website'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(asked, 'l1');
      expect(find.text('https://eydia.in/s/main'), findsOneWidget);
      expect(find.text('Your website is live.'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Rebuild'), findsOneWidget);
    });

    testWidgets('an existing site: open, copy, share, rebuild', (tester) async {
      // The clipboard is a platform call: answer it so the copy can finish.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      Uri? opened;
      await pump(
        tester,
        load: (_) async => site(),
        open: (u) async {
          opened = u;
          return true;
        },
      );
      expect(find.text('Main branch'), findsOneWidget);
      expect(find.byTooltip('Copy the link'), findsOneWidget);
      expect(find.byTooltip('Share the link'), findsOneWidget);

      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(opened.toString(), 'https://eydia.in/s/main');

      await tester.tap(find.byTooltip('Copy the link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Link copied.'), findsOneWidget);
    });

    testWidgets('rebuilding asks first', (tester) async {
      var built = 0;
      await pump(
        tester,
        load: (_) async => site(),
        generate: (_) async {
          built++;
          return site();
        },
      );
      await tester.tap(find.text('Rebuild'));
      await tester.pumpAndSettle();
      expect(find.text('Rebuild your website?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(built, 0);

      await tester.tap(find.text('Rebuild'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Rebuild'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(built, 1);
      expect(find.text('Your website was rebuilt.'), findsOneWidget);
    });

    testWidgets('a refused build shows why and keeps the button', (
      tester,
    ) async {
      await pump(
        tester,
        generate: (_) async => throw ApiException(
          'No plan.',
          statusCode: 403,
          code: 'plan_required',
        ),
      );
      await tester.tap(find.text('Create my website'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Create my website'), findsOneWidget);
      expect(
        find.text(
          'This account has no active plan right now, so this is switched off.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a status that cannot load can be retried', (tester) async {
      var tries = 0;
      await pump(
        tester,
        load: (_) async {
          tries++;
          if (tries == 1) throw ApiException('Server is busy.');
          return site();
        },
      );
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('https://eydia.in/s/main'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await pump(
        tester,
        load: (_) async => site(),
        textScale: 1.5,
        size: const Size(360, 640),
      );
      expectNoRealErrors(tester);
    });
  });
}
