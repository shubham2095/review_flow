import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_inbox_screen.dart';
import 'package:review_flow/services/inbox_tools.dart';
import 'package:review_flow/services/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

WaConversation _chat(
  String id,
  String name, {
  String? at,
  bool hot = false,
  int unread = 0,
}) => WaConversation.fromJson({
  'id': id,
  'status': 'open',
  'unread_count': unread,
  'window_open': true,
  'last_message_preview': 'Hello',
  'last_message_at': at,
  'contact': {
    'id': 'c-$id',
    'name': name,
    'phone': '919876543210',
    'is_hot': hot,
  },
});

void main() {
  group('newestFirst', () {
    test('the latest message is first, the oldest last', () {
      final r = newestFirst([
        _chat('old', 'Old', at: '2026-12-01T09:00:00'),
        _chat('new', 'New', at: '2026-12-24T09:00:00'),
        _chat('mid', 'Mid', at: '2026-12-10T09:00:00'),
      ]);
      expect(r.map((c) => c.id), ['new', 'mid', 'old']);
    });

    test('a chat without a time goes last, equal times keep their order', () {
      final r = newestFirst([
        _chat('none', 'None'),
        _chat('a', 'A', at: '2026-12-10T09:00:00'),
        _chat('b', 'B', at: '2026-12-10T09:00:00'),
      ]);
      expect(r.map((c) => c.id), ['a', 'b', 'none']);
    });

    test('the list given is not changed', () {
      final list = [
        _chat('old', 'Old', at: '2026-12-01T09:00:00'),
        _chat('new', 'New', at: '2026-12-24T09:00:00'),
      ];
      newestFirst(list);
      expect(list.first.id, 'old');
    });
  });

  group('the Inbox list', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = AppUser(
        id: 'u1',
        name: 'Owner',
        email: 'o@example.com',
        permissions: null,
      );
    });
    tearDown(Session.clear);

    // The server sends hot leads first, then the newest.
    final fromServer = [
      _chat('hot', 'Hot Harish', at: '2026-12-02T09:00:00', hot: true),
      _chat('c1', 'Newest Neha', at: '2026-12-24T09:00:00', unread: 1),
      _chat('c2', 'Middle Manoj', at: '2026-12-15T09:00:00'),
      _chat('c3', 'Oldest Om', at: '2026-12-01T09:00:00', unread: 2),
    ];

    Future<void> open(WidgetTester tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(900, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppInboxScreen(
            embedded: true,
            loadAgents: () async => const [],
            fetchPage:
                ({String search = '', String? status, int page = 1}) async =>
                    WaConversationPage(items: fromServer, page: 1, lastPage: 1),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
    }

    List<String> order(WidgetTester tester, List<String> names) {
      final tops = {
        for (final n in names) n: tester.getTopLeft(find.text(n)).dy,
      };
      return (tops.keys.toList()..sort((a, b) => tops[a]!.compareTo(tops[b]!)));
    }

    const names = ['Hot Harish', 'Newest Neha', 'Middle Manoj', 'Oldest Om'];

    testWidgets('All: latest to oldest, the hot lead sits by its time', (
      tester,
    ) async {
      await open(tester);
      expect(order(tester, names), [
        'Newest Neha',
        'Middle Manoj',
        'Hot Harish',
        'Oldest Om',
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Unread is latest first too', (tester) async {
      await open(tester);
      await tester.tap(find.text('Unread'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(order(tester, ['Newest Neha', 'Oldest Om']), [
        'Newest Neha',
        'Oldest Om',
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Hot keeps the server order (hottest first)', (tester) async {
      final hotOnly = [
        _chat('h1', 'Hot Harish', at: '2026-12-02T09:00:00', hot: true),
        _chat('h2', 'Hot Hema', at: '2026-12-20T09:00:00', hot: true),
      ];
      fromServer
        ..clear()
        ..addAll(hotOnly);
      await open(tester);
      await tester.tap(find.text('Hot'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(order(tester, ['Hot Harish', 'Hot Hema']), [
        'Hot Harish',
        'Hot Hema',
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
