import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/screens/admin_support_screen.dart';
import 'package:review_flow/screens/support_screen.dart';
import 'package:review_flow/services/admin_service.dart';
import 'package:review_flow/services/support_paths.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

Map<String, dynamic> _t(
  int i, {
  String status = 'open',
  String priority = 'medium',
  String? reply,
  String category = 'technical',
}) => {
  'id': 'u$i',
  'ticket_id': 'TKT-$i',
  'subject': 'Subject $i',
  'description': 'Description of ticket $i',
  'priority': priority,
  'status': status,
  'category': category,
  'admin_reply': reply,
  'replied_at': reply == null ? null : '2026-12-20T10:00:00Z',
  'resolved_at': status == 'resolved' ? '2026-12-21T10:00:00Z' : null,
  'user_name': 'Asha',
  'user_email': 'asha@example.com',
  'tenant_name': 'Shine Salon',
  'created_at': '2026-12-10T10:00:00Z',
};

TicketPage _page(
  List<Map<String, dynamic>> items, {
  int page = 1,
  int last = 1,
  int? total,
}) => TicketPage.fromJson({
  'tickets': items,
  'meta': {
    'current_page': page,
    'last_page': last,
    'total': total ?? items.length,
  },
});

class _Calls {
  final lists = <({String? status, String search, int page})>[];
  final created = <Map<String, String>>[];
  final fetched = <String>[];
}

SupportActions _actions(
  _Calls c, {
  required Future<TicketPage> Function(String? status, String search, int page)
  list,
  Future<SupportTicket> Function(String id)? get,
}) => SupportActions(
  list: ({String? status, String search = '', int page = 1}) {
    c.lists.add((status: status, search: search, page: page));
    return list(status, search, page);
  },
  get: (id) {
    c.fetched.add(id);
    return get == null
        ? Future.value(SupportTicket.fromJson(_t(int.parse(id.substring(1)))))
        : get(id);
  },
  create:
      ({
        required String subject,
        required String description,
        required String category,
        String priority = 'medium',
      }) async {
        c.created.add({
          'subject': subject,
          'description': description,
          'category': category,
          'priority': priority,
        });
        return SupportTicket.fromJson(_t(99));
      },
);

Future<void> _open(WidgetTester tester, SupportActions a) async {
  ignoreFontErrors();
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: SupportScreen(actions: a)));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  group('paths and pages', () {
    test('the company list and the admin list build their own address', () {
      expect(supportTicketsPath(base: '/support'), '/support');
      expect(
        supportTicketsPath(base: '/support', status: 'open', page: 2),
        '/support?status=open&page=2',
      );
      expect(supportTicketsPath(page: 1), '/support/admin/all');
      expect(supportTicketsPath(page: 3), '/support/admin/all?page=3');
      expect(
        supportTicketsPath(base: '/support', search: 'a b'),
        '/support?search=a+b',
      );
    });

    test('a page knows if more is coming', () {
      final p = _page([_t(1)], page: 1, last: 3, total: 41);
      expect(p.hasMore, isTrue);
      expect(p.total, 41);
      expect(_page([_t(1)], page: 3, last: 3).hasMore, isFalse);
    });

    test('a reply with no meta still reads', () {
      final p = TicketPage.fromJson({
        'tickets': [_t(1), _t(2)],
      });
      expect(p.tickets.length, 2);
      expect(p.page, 1);
      expect(p.lastPage, 1);
      expect(p.total, 2);
    });

    test('resolved date is read', () {
      final t = SupportTicket.fromJson(_t(1, status: 'resolved'));
      expect(t.resolvedAt, isNotNull);
      expect(SupportTicket.fromJson(_t(1)).resolvedAt, isNull);
    });
  });

  group('support screen', () {
    testWidgets('lists tickets with search and status filters', (tester) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(c, list: (s, q, p) async => _page([_t(1), _t(2)])),
      );
      expect(find.text('Subject 1'), findsOneWidget);
      expect(find.text('Subject 2'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      expect(find.text('Load more  ·  2 of 2'), findsNothing);
    });

    testWidgets('a status filter asks the server', (tester) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(
          c,
          list: (s, q, p) async => _page(s == 'resolved' ? [] : [_t(1)]),
        ),
      );
      await tester.tap(find.text('Resolved').first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(c.lists.last.status, 'resolved');
      expect(c.lists.last.page, 1);
      expect(find.text('No tickets match'), findsOneWidget);
    });

    testWidgets('typing in search asks the server after a pause', (
      tester,
    ) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(c, list: (s, q, p) async => _page(q == 'zzz' ? [] : [_t(1)])),
      );
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.lists.length, 1, reason: 'not yet, still typing');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 600));
      expect(c.lists.last.search, 'zzz');
      expect(find.text('No tickets match'), findsOneWidget);
    });

    testWidgets('more pages load on request and are added below', (
      tester,
    ) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(
          c,
          list: (s, q, p) async => p == 1
              ? _page([_t(1), _t(2)], page: 1, last: 2, total: 3)
              : _page([_t(3)], page: 2, last: 2, total: 3),
        ),
      );
      expect(find.text('Subject 3'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Load more  ·  2 of 3'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Load more  ·  2 of 3'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(c.lists.last.page, 2);
      expect(find.text('Subject 3', skipOffstage: false), findsOneWidget);
      expect(find.textContaining('Load more'), findsNothing);
    });

    testWidgets('a ticket opens, then shows a reply that came in since', (
      tester,
    ) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(
          c,
          list: (s, q, p) async =>
              _page([_t(1, priority: 'urgent', category: 'billing')]),
          get: (id) async => SupportTicket.fromJson(
            _t(
              1,
              status: 'resolved',
              priority: 'urgent',
              category: 'billing',
              reply: 'Fixed now',
            ),
          ),
        ),
      );
      await tester.tap(find.text('Subject 1'));
      await tester.pumpAndSettle();
      expect(c.fetched, ['u1']);
      expect(find.text('Fixed now'), findsOneWidget);
      expect(find.textContaining('URGENT PRIORITY'), findsWidgets);
      expect(find.textContaining('Billing'), findsWidgets);
      expect(find.textContaining('Resolved on'), findsOneWidget);
    });

    testWidgets('a failed refresh keeps what the list had', (tester) async {
      final c = _Calls();
      await _open(
        tester,
        _actions(
          c,
          list: (s, q, p) async => _page([_t(1)]),
          get: (id) async => throw Exception('offline'),
        ),
      );
      await tester.tap(find.text('Subject 1'));
      await tester.pumpAndSettle();
      expect(find.text('Description of ticket 1'), findsOneWidget);
      expect(find.text('Waiting for a reply from our team.'), findsOneWidget);
    });

    testWidgets('a new ticket carries its priority and shows the number', (
      tester,
    ) async {
      final c = _Calls();
      await _open(tester, _actions(c, list: (s, q, p) async => _page([_t(1)])));
      await tester.tap(find.text('New ticket'));
      await tester.pumpAndSettle();
      expect(find.text('How urgent is it?'), findsOneWidget);
      await tester.tap(find.text('Urgent'));
      await tester.pump();
      await tester.tap(find.text('Billing'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Subject'),
        'Cannot pay',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'What is the problem?'),
        'The payment page does not open at all',
      );
      await tester.tap(find.text('Send ticket'));
      await tester.pumpAndSettle();
      expect(c.created.single, {
        'subject': 'Cannot pay',
        'description': 'The payment page does not open at all',
        'category': 'billing',
        'priority': 'urgent',
      });
      expect(
        find.text('Ticket TKT-99 sent. We will reply here.'),
        findsOneWidget,
      );
    });

    testWidgets('priority is medium unless changed', (tester) async {
      final c = _Calls();
      await _open(tester, _actions(c, list: (s, q, p) async => _page([_t(1)])));
      await tester.tap(find.text('New ticket'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Subject'), 'Hi');
      await tester.enterText(
        find.widgetWithText(TextField, 'What is the problem?'),
        'Something is not working properly',
      );
      await tester.tap(find.text('Send ticket'));
      await tester.pumpAndSettle();
      expect(c.created.single['priority'], 'medium');
    });

    testWidgets('no tickets yet shows no search box', (tester) async {
      final c = _Calls();
      await _open(tester, _actions(c, list: (s, q, p) async => _page([])));
      expect(find.text('No tickets yet'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  testWidgets('a small phone with big text does not overflow', (tester) async {
    ignoreFontErrors();
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = _Calls();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.5),
          ),
          child: SupportScreen(
            actions: _actions(
              c,
              list: (s, q, p) async => _page(
                [_t(1, priority: 'urgent', reply: 'Done')],
                last: 2,
                total: 30,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expectNoRealErrors(tester);
    await tester.tap(find.text('Subject 1'));
    await tester.pumpAndSettle();
    expectNoRealErrors(tester);
    Navigator.of(tester.element(find.byType(SupportScreen))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('New ticket'));
    await tester.pumpAndSettle();
    expectNoRealErrors(tester);
  });

  group('admin support screen', () {
    AdminTicketActions adminActions(
      _Calls c,
      Future<TicketPage> Function(String? s, String q, int p) list, {
      List<Map<String, String>>? replies,
    }) => AdminTicketActions(
      list: ({String? status, String search = '', int page = 1}) {
        c.lists.add((status: status, search: search, page: page));
        return list(status, search, page);
      },
      reply: (id, {required String reply, required String status}) async {
        replies?.add({'id': id, 'reply': reply, 'status': status});
        return SupportTicket.fromJson(_t(1, status: status, reply: reply));
      },
    );

    Future<void> openAdmin(WidgetTester tester, AdminTicketActions a) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: AdminSupportScreen(actions: a)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('loads the next page of all companies', (tester) async {
      final c = _Calls();
      await openAdmin(
        tester,
        adminActions(
          c,
          (s, q, p) async => p == 1
              ? _page(
                  [_t(1, priority: 'urgent'), _t(2)],
                  page: 1,
                  last: 2,
                  total: 3,
                )
              : _page([_t(3)], page: 2, last: 2, total: 3),
        ),
      );
      expect(find.text('URGENT'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Load more  ·  2 of 3'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Load more  ·  2 of 3'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      expect(c.lists.last.page, 2);
      expect(find.text('Subject 3', skipOffstage: false), findsOneWidget);
    });

    testWidgets('the ticket sheet shows priority, category and number', (
      tester,
    ) async {
      final c = _Calls();
      await openAdmin(
        tester,
        adminActions(
          c,
          (s, q, p) async =>
              _page([_t(1, priority: 'high', category: 'account')]),
        ),
      );
      await tester.tap(find.text('Subject 1'));
      await tester.pumpAndSettle();
      expect(find.text('HIGH PRIORITY'), findsOneWidget);
      expect(find.textContaining('TKT-1  ·  Account'), findsOneWidget);
    });

    testWidgets('a reply goes with the chosen status', (tester) async {
      final c = _Calls();
      final replies = <Map<String, String>>[];
      await openAdmin(
        tester,
        adminActions(c, (s, q, p) async => _page([_t(1)]), replies: replies),
      );
      await tester.tap(find.text('Subject 1'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Your reply'),
        'We are on it',
      );
      await tester.tap(find.text('Send reply'));
      await tester.pumpAndSettle();
      expect(replies.single, {
        'id': 'u1',
        'reply': 'We are on it',
        'status': 'in_progress',
      });
      expect(c.lists.length, greaterThan(1), reason: 'list reloaded');
    });
  });
}
