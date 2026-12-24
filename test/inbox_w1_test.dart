import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/agents_models.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/message_info_sheet.dart';
import 'package:review_flow/screens/whatsapp_inbox_screen.dart';
import 'package:review_flow/services/inbox_tools.dart';
import 'package:review_flow/services/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

WaConversation _chat(
  String id,
  String name, {
  String agent = '',
  int unread = 0,
  String preview = 'Hello',
  String phone = '919876543210',
  String? at = '2026-12-24T09:05:00',
  bool hot = false,
}) => WaConversation.fromJson({
  'id': id,
  'status': 'open',
  'unread_count': unread,
  'window_open': true,
  'last_message_preview': preview,
  'last_message_at': at,
  'contact': {'id': 'c-$id', 'name': name, 'phone': phone, 'is_hot': hot},
  if (agent.isNotEmpty) 'assigned_agent': {'id': 'a1', 'name': agent},
});

AppUser _user({List<String>? permissions}) => AppUser(
  id: 'u1',
  name: 'Owner',
  email: 'o@example.com',
  permissions: permissions,
);

void main() {
  group('filterByAgent', () {
    final chats = [
      _chat('1', 'Priya', agent: 'Asha Rao'),
      _chat('2', 'Ravi'),
      _chat('3', 'Meena', agent: 'asha rao '),
      _chat('4', 'Kiran', agent: 'Dev'),
    ];

    test('null keeps everyone', () {
      expect(filterByAgent(chats, null), hasLength(4));
    });

    test('one agent, matched by name without caring for case or spaces', () {
      final r = filterByAgent(chats, 'Asha Rao');
      expect(r.map((c) => c.id), ['1', '3']);
    });

    test('unassigned keeps the chats nobody has taken', () {
      expect(filterByAgent(chats, kUnassignedAgent).map((c) => c.id), ['2']);
    });

    test('an agent with no chats gives an empty list', () {
      expect(filterByAgent(chats, 'Nobody'), isEmpty);
    });
  });

  group('pinnedFirst', () {
    final chats = [_chat('1', 'A'), _chat('2', 'B'), _chat('3', 'C')];

    test('pinned chats move up and keep their own order', () {
      expect(pinnedFirst(chats, {'3', '2'}).map((c) => c.id), ['2', '3', '1']);
    });

    test('nothing pinned changes nothing', () {
      expect(pinnedFirst(chats, {}).map((c) => c.id), ['1', '2', '3']);
    });

    test('a pin for a chat that is not loaded is ignored', () {
      expect(pinnedFirst(chats, {'zzz'}).map((c) => c.id), ['1', '2', '3']);
    });
  });

  group('WaPins', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('saved per account and read back', () async {
      await WaPins.save('u1', {'a', 'b'});
      await WaPins.save('u2', {'c'});
      expect(await WaPins.load('u1'), {'a', 'b'});
      expect(await WaPins.load('u2'), {'c'});
      expect(await WaPins.load('u3'), isEmpty);
    });

    test('unpinning the last one clears the saved list', () async {
      await WaPins.save('u1', {'a'});
      await WaPins.save('u1', {});
      expect(await WaPins.load('u1'), isEmpty);
    });
  });

  group('CSV report', () {
    test('a cell is quoted when it needs to be', () {
      expect(csvCell('plain'), 'plain');
      expect(csvCell('a,b'), '"a,b"');
      expect(csvCell('say "hi"'), '"say ""hi"""');
      expect(csvCell('two\nlines'), '"two\nlines"');
    });

    test('a customer cannot plant a spreadsheet formula', () {
      expect(csvCell('=HYPERLINK("http://x")'), startsWith('"\'='));
      expect(csvCell('@SUM(A1)'), "'@SUM(A1)");
      expect(csvCell('-5+3'), "'-5+3");
      expect(csvCell('+cmd'), "'+cmd");
    });

    test('a phone number with its plus is left alone', () {
      expect(csvCell('+919876543210'), '+919876543210');
    });

    test('the columns are the ones the web report has', () {
      final csv = chatReportCsv([
        _chat('1', 'Priya', agent: 'Asha Rao', unread: 2, preview: 'Price?'),
        _chat('2', '', phone: '919811112222', preview: 'Hi, there', at: null),
      ]);
      final lines = csv.split('\n');
      expect(
        lines.first,
        'Contact,Phone,Status,Unread,Agent,Last message,Last activity',
      );
      expect(
        lines[1],
        'Priya,+919876543210,open,2,Asha Rao,Price?,2026-12-24 09:05',
      );
      expect(lines[2], 'Unknown,+919811112222,open,0,,"Hi, there",');
    });

    test('no chats is just the header', () {
      expect(chatReportCsv([]).split('\n'), hasLength(1));
    });

    test('the file name carries the date', () {
      expect(
        chatReportFileName(DateTime(2026, 12, 4)),
        'chat_report_2026-12-04.csv',
      );
    });
  });

  group('Message info', () {
    WaMessage msg(Map<String, dynamic> j) =>
        WaMessage.fromJson({'id': 'm1', 'type': 'text', ...j});

    test('the dates and error come from the server', () {
      final m = msg({
        'direction': 'outbound',
        'status': 'failed',
        'body': 'Hi',
        'sent_at': '2026-12-24T10:00:00',
        'failed_at': '2026-12-24T10:00:05',
        'error_code': 131047,
        'error_message': 'Re-engagement message',
      });
      expect(m.sentAt, DateTime(2026, 12, 24, 10));
      expect(m.deliveredAt, isNull);
      expect(m.failedAt, isNotNull);
      expect(m.errorCode, '131047');
    });

    test('the message is summarised by text, place or file', () {
      expect(MessageInfoSheet.summary(msg({'body': ' Hi '})), 'Hi');
      expect(
        MessageInfoSheet.summary(
          msg({
            'body': '',
            'location': {'latitude': 19.07, 'longitude': 72.87, 'name': 'Shop'},
          }),
        ),
        'Shop',
      );
      expect(
        MessageInfoSheet.summary(
          msg({
            'body': '',
            'attachments': [
              {'type': 'document', 'file_name': 'menu.pdf'},
            ],
          }),
        ),
        'menu.pdf',
      );
      expect(
        MessageInfoSheet.summary(msg({'body': '', 'type': 'sticker'})),
        '[sticker]',
      );
    });

    test('the status in words', () {
      expect(MessageInfoSheet.statusLabel(msg({'status': 'read'})), 'Read');
      expect(MessageInfoSheet.statusLabel(msg({'status': ''})), 'Unknown');
    });

    Future<void> pump(
      WidgetTester tester,
      WaMessage m, {
      double scale = 1,
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = scale == 1
          ? const Size(420, 1000)
          : const Size(360, 640);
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
          home: Scaffold(body: MessageInfoSheet(message: m)),
        ),
      );
    }

    testWidgets('a sent message shows when it was sent, delivered and read', (
      tester,
    ) async {
      await pump(
        tester,
        msg({
          'direction': 'outbound',
          'status': 'delivered',
          'body': 'Your order is ready',
          'sent_at': '2026-12-24T10:00:00',
          'delivered_at': '2026-12-24T10:05:00',
        }),
      );
      expect(find.text('Your order is ready'), findsOneWidget);
      expect(find.text('Delivered'), findsWidgets);
      expect(find.text('Sent by you'), findsOneWidget);
      expect(find.text('24 Dec 2026, 10:00 AM'), findsOneWidget);
      expect(find.text('24 Dec 2026, 10:05 AM'), findsOneWidget);
      // Not read yet.
      expect(find.text('Not yet'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('a failed message says why, with Meta\'s number', (
      tester,
    ) async {
      await pump(
        tester,
        msg({
          'direction': 'outbound',
          'status': 'failed',
          'body': 'Hi',
          'error_code': '131047',
          'error_message': 'Re-engagement message',
        }),
      );
      expect(find.textContaining('Re-engagement message'), findsOneWidget);
      expect(find.textContaining('(Error 131047)'), findsOneWidget);
    });

    testWidgets('a customer message shows Received, not Delivered', (
      tester,
    ) async {
      await pump(
        tester,
        msg({
          'direction': 'inbound',
          'status': 'received',
          'body': 'Price?',
          'created_at': '2026-12-24T09:00:00',
        }),
      );
      expect(find.text('From the customer'), findsOneWidget);
      expect(find.text('Received'), findsOneWidget);
      expect(find.text('Delivered'), findsNothing);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await pump(
        tester,
        msg({
          'direction': 'outbound',
          'status': 'failed',
          'body': 'A long message ' * 20,
          'error_message': 'A long reason from Meta ' * 6,
          'error_code': '131047',
        }),
        scale: 1.5,
      );
      expectNoRealErrors(tester);
    });
  });

  group('the Inbox', () {
    final chats = [
      _chat('1', 'Priya', agent: 'Asha Rao', unread: 2),
      _chat('2', 'Ravi'),
      _chat('3', 'Meena', agent: 'Asha Rao'),
    ];

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = _user();
    });
    tearDown(Session.clear);

    Future<void> pump(
      WidgetTester tester, {
      double scale = 1,
      Size size = const Size(900, 1100),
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
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: WhatsAppInboxScreen(
            embedded: true,
            fetchPage:
                ({String search = '', String? status, int page = 1}) async =>
                    WaConversationPage(items: chats, page: 1, lastPage: 1),
            loadAgents: () async => const [
              WaAssignable(id: 'a1', name: 'Asha Rao'),
              WaAssignable(id: 'a2', name: 'Dev', isMe: true),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    }

    List<String> order(WidgetTester tester) {
      final names = ['Priya', 'Ravi', 'Meena'];
      final seen = <MapEntry<double, String>>[];
      for (final n in names) {
        final f = find.text(n);
        if (f.evaluate().isNotEmpty) {
          seen.add(MapEntry(tester.getTopLeft(f.first).dy, n));
        }
      }
      seen.sort((a, b) => a.key.compareTo(b.key));
      return seen.map((e) => e.value).toList();
    }

    testWidgets(
      'the filter row has Pinned, the agent chip, and the report button',
      (tester) async {
        await pump(tester);
        expect(find.text('Pinned'), findsOneWidget);
        expect(find.text('All agents'), findsOneWidget);
        expect(find.byTooltip('Download chat report'), findsOneWidget);
        expect(order(tester), ['Priya', 'Ravi', 'Meena']);
        await leave(tester);
      },
    );

    testWidgets('choosing an agent shows only that agent\'s chats', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('All agents'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Show chats of'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);
      expect(find.text('Dev (you)'), findsOneWidget);

      await tester.tap(find.text('Asha Rao').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(order(tester), ['Priya', 'Meena']);
      expect(find.text('Ravi'), findsNothing);
      await leave(tester);
    });

    testWidgets('Unassigned shows the chats nobody has taken', (tester) async {
      await pump(tester);
      await tester.tap(find.text('All agents'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Unassigned'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(order(tester), ['Ravi']);
      await leave(tester);
    });

    testWidgets('an agent with no chats says so', (tester) async {
      await pump(tester);
      await tester.tap(find.text('All agents'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Dev (you)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('No chats for this agent'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('holding a chat pins it to the top, and Pinned shows it', (
      tester,
    ) async {
      await pump(tester);
      await tester.longPress(find.text('Ravi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Pin chat to the top'), findsOneWidget);
      await tester.tap(find.text('Pin chat to the top'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Chat pinned.'), findsOneWidget);
      expect(order(tester).first, 'Ravi');
      expect(await WaPins.load('u1'), {'2'});

      await tester.tap(find.text('Pinned'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(order(tester), ['Ravi']);
      await leave(tester);
    });

    testWidgets('pins saved earlier are there when the Inbox opens', (
      tester,
    ) async {
      await WaPins.save('u1', {'3'});
      await pump(tester);
      expect(order(tester).first, 'Meena');
      await leave(tester);
    });

    testWidgets('a pinned chat can be unpinned', (tester) async {
      await WaPins.save('u1', {'3'});
      await pump(tester);
      await tester.longPress(find.text('Meena'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Unpin chat'), findsOneWidget);
      await tester.tap(find.text('Unpin chat'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Chat unpinned.'), findsOneWidget);
      expect(await WaPins.load('u1'), isEmpty);
      await leave(tester);
    });

    testWidgets('someone who cannot see agents gets no agent chip', (
      tester,
    ) async {
      Session.user.value = _user(permissions: ['conversations.view']);
      await pump(tester);
      expect(find.text('All agents'), findsNothing);
      expect(find.text('Pinned'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('the Pinned filter with nothing pinned explains how', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Pinned'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('No pinned chats yet'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await WaPins.save('u1', {'1'});
      await pump(tester, scale: 1.5, size: const Size(360, 640));
      expectNoRealErrors(tester);
      await leave(tester);
    });
  });
}
