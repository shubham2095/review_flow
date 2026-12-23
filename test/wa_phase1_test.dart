import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/send_location_sheet.dart';
import 'package:review_flow/screens/whatsapp_chat_screen.dart';
import 'package:review_flow/services/session.dart';
import 'package:review_flow/widgets/hot_lead_card.dart';
import 'package:review_flow/widgets/hot_scan_bar.dart';
import 'package:review_flow/widgets/location_tile.dart';

import 'test_helpers.dart';

AppUser _user({List<String>? permissions}) => AppUser(
  id: '1',
  name: 'Asha',
  email: 'asha@example.com',
  permissions: permissions,
);

WaConversation _conversation({String? botUntil, bool hot = false}) =>
    WaConversation.fromJson({
      'id': 'conv-1',
      'status': 'open',
      'unread_count': 0,
      'window_open': true,
      'last_message_preview': 'Hello',
      'bot_paused_until': botUntil,
      'contact': {
        'id': 'c1',
        'name': 'Priya',
        'phone': '919876543210',
        'is_hot': hot,
        'hot_score': hot ? 87 : null,
        'hot_reason': hot ? 'Asked for the price twice' : '',
      },
    });

Future<void> _wide(
  WidgetTester tester, {
  double w = 420,
  double h = 1000,
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('models', () {
    test('a conversation knows when the AI is paused', () {
      final now = DateTime(2026, 12, 24, 10, 0);
      final c = _conversation(botUntil: '2026-12-24T10:15:00+00:00');
      c.botPausedUntil = now.add(const Duration(minutes: 5));
      expect(c.botPausedAt(now), isTrue);
      expect(c.botPausedAt(now.add(const Duration(minutes: 6))), isFalse);
      c.botPausedUntil = null;
      expect(c.botPausedAt(now), isFalse);
    });

    test('bot_paused_until is read from the server', () {
      final c = _conversation(botUntil: '2999-01-01T00:00:00+00:00');
      expect(c.botPausedUntil, isNotNull);
      expect(c.botPausedAt(DateTime.now()), isTrue);
      expect(_conversation().botPausedUntil, isNull);
    });

    test('hot score and reason are read, and the hot mark can come off', () {
      final c = _conversation(hot: true);
      expect(c.contact.isHot, isTrue);
      expect(c.contact.hotScore, 87);
      expect(c.contact.hotReason, 'Asked for the price twice');
      final cold = c.contact.withoutHot();
      expect(cold.isHot, isFalse);
      expect(cold.hotScore, isNull);
      expect(cold.hotReason, '');
      expect(cold.name, 'Priya');
      expect(cold.id, 'c1');
    });

    test('a contact record carries the score', () {
      final r = WaContactRecord.fromJson({
        'id': 'c1',
        'phone': '919876543210',
        'is_hot': true,
        'hot_score': '92',
        'hot_reason': 'Ready to buy',
      });
      expect(r.hotScore, 92);
      expect(WaContactRecord.fromJson({'id': 'c2'}).hotScore, isNull);
    });

    test('a location message carries its place', () {
      final m = WaMessage.fromJson({
        'id': 'm1',
        'direction': 'outbound',
        'type': 'location',
        'body': '📍 Our shop',
        'location': {
          'latitude': '19.0760',
          'longitude': 72.8777,
          'name': 'Our shop',
          'address': 'MG Road',
        },
      });
      expect(m.location, isNotNull);
      expect(m.location!.latitude, 19.076);
      expect(m.location!.longitude, 72.8777);
      expect(m.location!.title, 'Our shop');
      expect(m.location!.address, 'MG Road');
      expect(
        m.location!.mapsUri.toString(),
        'https://www.google.com/maps/search/?api=1&query=19.076,72.8777',
      );
    });

    test('a message without a usable place has none', () {
      expect(WaMessage.fromJson({'id': 'm', 'type': 'text'}).location, isNull);
      expect(WaLocation.tryParse({'latitude': null, 'longitude': 1}), isNull);
      expect(WaLocation.tryParse({'latitude': 'x', 'longitude': 1}), isNull);
      expect(WaLocation.tryParse({'latitude': 99, 'longitude': 1}), isNull);
      expect(WaLocation.tryParse('nope'), isNull);
    });

    test('a place is named by name, then address, then coordinates', () {
      expect(
        const WaLocation(
          latitude: 1,
          longitude: 2,
          name: 'A',
          address: 'B',
        ).title,
        'A',
      );
      expect(
        const WaLocation(latitude: 1, longitude: 2, address: 'B').title,
        'B',
      );
      expect(
        const WaLocation(latitude: 19.076, longitude: 72.8777).title,
        '19.07600, 72.87770',
      );
    });
  });

  group('service paths', () {
    final source = File(
      'lib/services/whatsapp_service.dart',
    ).readAsStringSync();

    test('the new calls go to the routes the server has', () {
      expect(source, contains("'/whatsapp/conversations/\$id/bot'"));
      expect(source, contains("'/whatsapp/conversations/\$id/send-location'"));
      expect(source, contains("'/whatsapp/hot-list/scan'"));
      expect(source, contains("'/contacts/\$id/unhot'"));
    });

    test('pause and resume send the action the server expects', () {
      expect(source, contains("'action': pause ? 'pause' : 'resume'"));
    });

    test('the scan answer is a line of text, not a count', () {
      expect(source, contains("asStr(res['message'])"));
    });
  });

  group('HotScanBar', () {
    testWidgets('scanning shows the answer, rests, then reloads the list', (
      tester,
    ) async {
      await _wide(tester);
      var scans = 0;
      var reloads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HotScanBar(
              reloadAfter: const Duration(milliseconds: 50),
              onScanned: () => reloads++,
              scan: () async {
                scans++;
                return 'Scanning your chats for hot leads.';
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Scan chats'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(scans, 1);
      expect(find.text('Scanning your chats for hot leads.'), findsOneWidget);
      expect(find.text('Scanning'), findsOneWidget);
      expect(reloads, 1);

      // It rests: a second tap does not ask the AI again.
      await tester.tap(find.text('Scanning'), warnIfMissed: false);
      await tester.pump();
      expect(scans, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    });

    testWidgets('a failed scan says why and can be tried again', (
      tester,
    ) async {
      await _wide(tester);
      var scans = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HotScanBar(
              onScanned: () {},
              scan: () async {
                scans++;
                throw Exception('boom');
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Scan chats'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Scan chats'), findsOneWidget);
      await tester.tap(find.text('Scan chats'));
      await tester.pump();
      expect(scans, 2);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await _wide(tester, w: 360, h: 640);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(body: HotScanBar(onScanned: () {})),
        ),
      );
      expectNoRealErrors(tester);
    });
  });

  group('HotLeadCard', () {
    Future<void> pump(
      WidgetTester tester, {
      required List<String> removed,
      required List<String> asked,
      Object? failWith,
    }) async {
      await _wide(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HotLeadCard(
              contactId: 'c1',
              name: 'Priya',
              score: 87,
              reason: 'Asked for the price twice',
              unhot: (id) async {
                asked.add(id);
                if (failWith != null) throw failWith;
              },
              onRemoved: () => removed.add('done'),
            ),
          ),
        ),
      );
    }

    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    testWidgets('shows the score and why', (tester) async {
      await pump(tester, removed: [], asked: []);
      expect(find.text('Hot lead'), findsOneWidget);
      expect(find.text('Score 87'), findsOneWidget);
      expect(find.text('Asked for the price twice'), findsOneWidget);
      expect(find.text('Remove from Hot List'), findsOneWidget);
    });

    testWidgets('asks first, then removes', (tester) async {
      final removed = <String>[];
      final asked = <String>[];
      await pump(tester, removed: removed, asked: asked);

      await tester.tap(find.text('Remove from Hot List'));
      await tester.pumpAndSettle();
      expect(find.text('Remove from the Hot List?'), findsOneWidget);
      expect(
        find.textContaining('Priya stays in your contacts'),
        findsOneWidget,
      );

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(asked, ['c1']);
      expect(removed, ['done']);
    });

    testWidgets('cancel changes nothing', (tester) async {
      final removed = <String>[];
      final asked = <String>[];
      await pump(tester, removed: removed, asked: asked);

      await tester.tap(find.text('Remove from Hot List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(asked, isEmpty);
      expect(removed, isEmpty);
    });

    testWidgets('a refused request leaves the mark and says so', (
      tester,
    ) async {
      final removed = <String>[];
      await pump(
        tester,
        removed: removed,
        asked: [],
        failWith: Exception('no'),
      );

      await tester.tap(find.text('Remove from Hot List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(removed, isEmpty);
      expect(find.text('Remove from Hot List'), findsOneWidget);
    });

    testWidgets('someone who may not edit contacts gets no button', (
      tester,
    ) async {
      Session.user.value = _user(permissions: ['contacts.view']);
      await pump(tester, removed: [], asked: []);
      expect(find.text('Score 87'), findsOneWidget);
      expect(find.text('Remove from Hot List'), findsNothing);
    });
  });

  group('LocationTile', () {
    Future<void> pump(WidgetTester tester, WaLocation place) async {
      await _wide(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LocationTile(place: place)),
        ),
      );
    }

    testWidgets('a named place with an address', (tester) async {
      await pump(
        tester,
        const WaLocation(
          latitude: 19.076,
          longitude: 72.8777,
          name: 'Our shop',
          address: 'MG Road, Mumbai',
        ),
      );
      expect(find.text('Our shop'), findsOneWidget);
      expect(find.text('MG Road, Mumbai'), findsOneWidget);
      expect(find.text('Open in Maps'), findsOneWidget);
    });

    testWidgets('a bare point shows its coordinates', (tester) async {
      await pump(
        tester,
        const WaLocation(latitude: 19.076, longitude: 72.8777),
      );
      expect(find.text('19.07600, 72.87770'), findsOneWidget);
    });
  });

  group('SendLocationSheet', () {
    Future<PickedLocation?> open(
      WidgetTester tester, {
      Future<String?> Function(String url)? resolve,
      required Future<void> Function() act,
    }) async {
      await _wide(tester);
      PickedLocation? result;
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await showModalBottomSheet<PickedLocation>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SendLocationSheet(resolve: resolve),
                    );
                    closed = true;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await act();
      await tester.pumpAndSettle();
      return closed ? result : null;
    }

    testWidgets('says what to do when nothing is pasted', (tester) async {
      final r = await open(
        tester,
        act: () async {
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r, isNull);
      expect(
        find.text('Paste a Google Maps link or the coordinates.'),
        findsOneWidget,
      );
    });

    testWidgets('coordinates close the sheet with the place and notes', (
      tester,
    ) async {
      final r = await open(
        tester,
        act: () async {
          await tester.enterText(
            find.widgetWithText(TextField, 'Google Maps link or coordinates'),
            '19.0760, 72.8777',
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'Place name (optional)'),
            'Our shop',
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'Address (optional)'),
            'MG Road',
          );
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r, isNotNull);
      expect(r!.latitude, 19.076);
      expect(r.longitude, 72.8777);
      expect(r.name, 'Our shop');
      expect(r.address, 'MG Road');
    });

    testWidgets('a name in the link is used when none is typed', (
      tester,
    ) async {
      final r = await open(
        tester,
        act: () async {
          await tester.enterText(
            find.widgetWithText(TextField, 'Google Maps link or coordinates'),
            'https://www.google.com/maps/place/Sharma+Sweets/@19.08,72.88,17z/data=!3d19.0760!4d72.8777',
          );
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r!.name, 'Sharma Sweets');
      expect(r.latitude, 19.076);
    });

    testWidgets('a short link is followed', (tester) async {
      final r = await open(
        tester,
        resolve: (url) async =>
            'https://www.google.com/maps/@19.0760,72.8777,15z',
        act: () async {
          await tester.enterText(
            find.widgetWithText(TextField, 'Google Maps link or coordinates'),
            'https://maps.app.goo.gl/AbC123',
          );
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r!.longitude, 72.8777);
    });

    testWidgets('a short link that cannot be opened stays open and explains', (
      tester,
    ) async {
      final r = await open(
        tester,
        resolve: (url) async => null,
        act: () async {
          await tester.enterText(
            find.widgetWithText(TextField, 'Google Maps link or coordinates'),
            'https://maps.app.goo.gl/AbC123',
          );
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r, isNull);
      expect(
        find.textContaining('Could not open that short link'),
        findsOneWidget,
      );
    });

    testWidgets('text with no place stays open and explains', (tester) async {
      final r = await open(
        tester,
        act: () async {
          await tester.enterText(
            find.widgetWithText(TextField, 'Google Maps link or coordinates'),
            'near the big temple',
          );
          await tester.tap(find.text('Send location'));
        },
      );
      expect(r, isNull);
      expect(find.textContaining('No place found in that'), findsOneWidget);
    });
  });

  group('the chat top bar', () {
    Future<void> pump(WidgetTester tester, WaConversation c) async {
      await _wide(tester);
      await tester.pumpWidget(
        MaterialApp(home: WhatsAppChatScreen(conversation: c)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    }

    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    testWidgets('AI on, when the chatbot is running', (tester) async {
      await pump(tester, _conversation());
      expect(find.text('AI on'), findsOneWidget);
      expect(find.text('AI paused'), findsNothing);
      await leave(tester);
    });

    testWidgets('AI paused, while a person is replying', (tester) async {
      await pump(tester, _conversation(botUntil: '2999-01-01T00:00:00+00:00'));
      expect(find.text('AI paused'), findsOneWidget);
      expect(find.text('AI on'), findsNothing);
      await leave(tester);
    });

    testWidgets('a pause that has run out reads as on', (tester) async {
      await pump(tester, _conversation(botUntil: '2020-01-01T00:00:00+00:00'));
      expect(find.text('AI on'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('someone who may not reply has no switch', (tester) async {
      Session.user.value = _user(permissions: ['conversations.view']);
      await pump(tester, _conversation());
      expect(find.text('AI on'), findsNothing);
      expect(find.text('AI paused'), findsNothing);
      await leave(tester);
    });

    testWidgets('the attach menu offers Location', (tester) async {
      await pump(tester, _conversation());
      await tester.tap(find.byTooltip('Attach a file'));
      // The chat behind keeps a loading animation going, so no pumpAndSettle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Location'), findsOneWidget);
      expect(find.text('Photo'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 400));
      await leave(tester);
    });
  });
}
