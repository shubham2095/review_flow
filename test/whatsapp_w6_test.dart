import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/agents_models.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/agents_screen.dart';
import 'package:review_flow/screens/whatsapp_blacklist_screen.dart';
import 'package:review_flow/screens/whatsapp_contacts_screen.dart';
import 'package:review_flow/screens/whatsapp_workflow_screen.dart';
import 'package:review_flow/services/flow_steps.dart';

import 'test_helpers.dart';

Future<void> _view(
  WidgetTester tester, {
  Size size = const Size(420, 1000),
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _scaled(Widget child, double scale) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: c!,
  ),
  home: child,
);

WaFlowStep _step(
  String key,
  String family,
  String type, {
  Map<String, dynamic> config = const {},
  bool entry = false,
}) => WaFlowStep(
  key: key,
  family: family,
  type: type,
  config: config,
  isEntry: entry,
);

WaBlacklistEntry _entry(
  String id,
  String phone, {
  String name = '',
  String reason = '',
  String source = 'manual',
}) => WaBlacklistEntry(
  id: id,
  phone: phone,
  name: name,
  reason: reason,
  source: source,
);

void main() {
  group('hot leads', () {
    test('priority words follow the web: 80 High, 50 Medium, else Low', () {
      expect(hotPriorityLabel(95), 'High');
      expect(hotPriorityLabel(80), 'High');
      expect(hotPriorityLabel(79), 'Medium');
      expect(hotPriorityLabel(50), 'Medium');
      expect(hotPriorityLabel(49), 'Low');
      expect(hotPriorityLabel(null), 'Medium');
    });

    testWidgets('a hot contact shows its priority and why it is hot', (
      tester,
    ) async {
      await _view(tester);
      await tester.pumpWidget(
        _scaled(
          WhatsAppContactsScreen(
            embedded: true,
            fetchPage:
                ({
                  String search = '',
                  bool hot = false,
                  bool blocked = false,
                  bool optedOut = false,
                  int page = 1,
                }) async => WaContactPage(
                  items: [
                    WaContactRecord.fromJson({
                      'id': '1',
                      'name': 'Priya',
                      'phone': '919876543210',
                      'is_hot': true,
                      'hot_score': 91,
                      'hot_reason': 'Asked for the price and a demo today',
                    }),
                    WaContactRecord.fromJson({
                      'id': '2',
                      'name': 'Amit',
                      'phone': '919811111111',
                      'is_hot': true,
                      'hot_score': 30,
                    }),
                    WaContactRecord.fromJson({
                      'id': '3',
                      'name': 'Neha',
                      'phone': '919822222222',
                    }),
                  ],
                  page: 1,
                  lastPage: 1,
                  total: 3,
                ),
          ),
          1,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Hot · High'), findsOneWidget);
      expect(find.text('Hot · Low'), findsOneWidget);
      expect(find.text('Asked for the price and a demo today'), findsOneWidget);
      // Someone who is not hot shows neither.
      expect(find.textContaining('Hot ·'), findsNWidgets(2));
    });
  });

  group('the black list', () {
    test('where a number came from is said in words', () {
      expect(_entry('1', '1', source: 'opt_out').sourceLabel, 'Opted out');
      expect(_entry('1', '1', source: 'manual').sourceLabel, 'Manual');
      expect(_entry('1', '1', source: '').sourceLabel, '');
    });

    testWidgets('each number shows its name, reason and source', (
      tester,
    ) async {
      await _view(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppBlacklistScreen(
            fetchEntries: (q) async => [
              _entry(
                'a',
                '919876543210',
                name: 'Ravi',
                reason: 'Spam',
                source: 'manual',
              ),
              _entry('b', '919811111111', source: 'opt_out'),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Ravi · 919876543210'), findsOneWidget);
      expect(find.textContaining('Spam · Manual'), findsOneWidget);
      expect(find.textContaining('Opted out'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('blocking a number sends its name and reason too', (
      tester,
    ) async {
      await _view(tester);
      final added = <List<String>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppBlacklistScreen(
            fetchEntries: (q) async => [],
            addEntry: (p, n, r) async => added.add([p, n, r]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Block a number').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(fields, findsNWidgets(3));
      await tester.enterText(fields.at(0), '+91 98765 43210');
      await tester.enterText(fields.at(1), 'Ravi');
      await tester.enterText(fields.at(2), 'Spam');
      await tester.tap(find.text('Block'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(added, [
        ['+91 98765 43210', 'Ravi', 'Spam'],
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a name is optional', (tester) async {
      await _view(tester);
      final added = <List<String>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppBlacklistScreen(
            fetchEntries: (q) async => [],
            addEntry: (p, n, r) async => added.add([p, n, r]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Block a number').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        '919876543210',
      );
      await tester.tap(find.text('Block'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(added.single, ['919876543210', '', '']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('automation steps', () {
    test('a straight flow is listed in order, the trigger is left out', () {
      final rows = flowRows(
        [
          _step('t', 'trigger', 'incoming_message', entry: true),
          _step(
            'b',
            'action',
            'send_template',
            config: {'template_name': 'hi'},
          ),
          _step('a', 'action', 'send_message', config: {'message': 'Hello'}),
        ],
        const [WaFlowEdge(from: 't', to: 'a'), WaFlowEdge(from: 'a', to: 'b')],
      );
      expect(rows.map((r) => r.step.key), ['a', 'b']);
      expect(rows.every((r) => r.depth == 0), isTrue);
    });

    test('a yes/no condition indents its two paths', () {
      final rows = flowRows(
        [
          _step('t', 'trigger', 'new_contact', entry: true),
          _step('c', 'condition', 'condition_has_tag', config: {'tag': 'vip'}),
          _step('y', 'action', 'send_message'),
          _step('n', 'action', 'add_tag', config: {'tag': 'new'}),
        ],
        const [
          WaFlowEdge(from: 't', to: 'c'),
          WaFlowEdge(from: 'c', to: 'y', branch: 'yes'),
          WaFlowEdge(from: 'c', to: 'n', branch: 'no'),
        ],
      );
      expect(rows.map((r) => r.step.key), ['c', 'y', 'n']);
      expect(rows[1].branch, 'Yes');
      expect(rows[1].depth, 1);
      expect(rows[2].branch, 'No');
      expect(rows[0].depth, 0);
    });

    test('a loop does not run forever and unlinked steps are not lost', () {
      final rows = flowRows(
        [
          _step('a', 'action', 'send_message', entry: true),
          _step('b', 'action', 'wait'),
          _step('lost', 'action', 'add_tag'),
        ],
        const [WaFlowEdge(from: 'a', to: 'b'), WaFlowEdge(from: 'b', to: 'a')],
      );
      expect(rows.map((r) => r.step.key), ['a', 'b', 'lost']);
    });

    test('links to a step that is gone are ignored', () {
      final rows = flowRows(
        [_step('a', 'action', 'send_message', entry: true)],
        const [WaFlowEdge(from: 'a', to: 'ghost')],
      );
      expect(rows.length, 1);
    });

    test('nothing to show for an empty flow', () {
      expect(flowRows(const [], const []), isEmpty);
    });

    test('each step is said in plain words', () {
      expect(
        flowStepTitle(_step('1', 'action', 'send_message')),
        'Send a message',
      );
      expect(
        flowStepDetail(
          _step('1', 'action', 'send_message', config: {'message': ' Hi '}),
        ),
        'Hi',
      );
      expect(
        flowStepDetail(_step('1', 'wait', 'wait', config: {'minutes': 5})),
        '5 minutes',
      );
      expect(
        flowStepDetail(_step('1', 'wait', 'wait', config: {'minutes': 60})),
        '1 hour',
      );
      expect(
        flowStepDetail(_step('1', 'wait', 'wait', config: {'minutes': 2880})),
        '2 days',
      );
      expect(
        flowStepDetail(_step('1', 'wait', 'wait', config: {'minutes': 1})),
        '1 minute',
      );
      expect(flowStepDetail(_step('1', 'wait', 'wait')), '');
      expect(
        flowStepTitle(_step('1', 'action', 'something_new')),
        'Something new',
      );
      expect(flowStepTitle(_step('1', 'action', '')), 'Step');
    });

    test('nodes and links are read from the server answer', () {
      final w = WaWorkflow.fromJson({
        'id': 'w',
        'name': 'Welcome',
        'status': 'active',
        'trigger_type': 'new_contact',
        'nodes': [
          {
            'node_key': 'n1',
            'family': 'action',
            'type': 'send_message',
            'config': {'message': 'Hi'},
            'is_entry': true,
          },
        ],
        'edges': [
          {'source_node_key': 'n1', 'target_node_key': 'n2', 'branch': 'true'},
        ],
      });
      expect(w.steps.single.isEntry, isTrue);
      expect(w.edges.single.branchLabel, 'Yes');
      expect(w.nodesCount, 1);
      expect(
        const WaFlowEdge(from: 'a', to: 'b', branch: 'default').branchLabel,
        '',
      );
    });

    WaWorkflow flow() => WaWorkflow(
      id: 'w',
      name: 'Welcome',
      description: '',
      status: 'active',
      triggerType: 'new_contact',
      triggerConfig: const {},
      nodesCount: 3,
      executionsCount: 0,
      steps: [
        _step('t', 'trigger', 'new_contact', entry: true),
        _step('m', 'action', 'send_message', config: {'message': 'Welcome!'}),
        _step('w', 'wait', 'wait', config: {'minutes': 10}),
      ],
      edges: const [
        WaFlowEdge(from: 't', to: 'm'),
        WaFlowEdge(from: 'm', to: 'w'),
      ],
    );

    testWidgets('the automation page lists what it does', (tester) async {
      await _view(tester, size: const Size(420, 1400));
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppWorkflowScreen(
            workflowId: 'w',
            loadFlow: (id) async => flow(),
            loadRuns: (id) async =>
                const WaExecutionPage(items: [], page: 1, lastPage: 1),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Then it does'), findsOneWidget);
      expect(find.text('Send a message'), findsOneWidget);
      expect(find.text('Welcome!'), findsOneWidget);
      expect(find.text('Wait'), findsOneWidget);
      expect(find.text('10 minutes'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await _view(tester, size: const Size(320, 1600));
      await tester.pumpWidget(
        _scaled(
          WhatsAppWorkflowScreen(
            workflowId: 'w',
            loadFlow: (id) async => flow(),
            loadRuns: (id) async =>
                const WaExecutionPage(items: [], page: 1, lastPage: 1),
          ),
          1.5,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expectNoRealErrors(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a flow with no steps shows no step list', (tester) async {
      await _view(tester, size: const Size(420, 1400));
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppWorkflowScreen(
            workflowId: 'w',
            loadFlow: (id) async => WaWorkflow(
              id: 'w',
              name: 'Empty',
              description: '',
              status: 'draft',
              triggerType: 'new_contact',
              triggerConfig: const {},
              nodesCount: 0,
              executionsCount: 0,
            ),
            loadRuns: (id) async =>
                const WaExecutionPage(items: [], page: 1, lastPage: 1),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Then it does'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('agent chats', () {
    const agent = WaAgent(
      id: 'ag',
      name: 'Rahul',
      email: 'rahul@shop.in',
      activeChats: 2,
    );
    WaAgentDetail detail() => const WaAgentDetail(
      agent: agent,
      chats: [
        WaAgentChat(
          id: 'c1',
          contactName: 'Priya',
          contactPhone: '919876543210',
          status: 'open',
        ),
        WaAgentChat(
          id: 'c2',
          contactName: '',
          contactPhone: '919811111111',
          status: 'pending',
        ),
      ],
    );

    Future<void> open(
      WidgetTester tester, {
      required Future<String> Function(String) unassign,
    }) async {
      await _view(tester, size: const Size(420, 1200));
      await tester.pumpWidget(
        MaterialApp(
          home: AgentDetailScreen(
            agent: agent,
            loadDetail: (id) async => detail(),
            loadStats: () async => {},
            unassign: unassign,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('unassigning asks first, then the chat leaves the list', (
      tester,
    ) async {
      final done = <String>[];
      await open(
        tester,
        unassign: (id) async {
          done.add(id);
          return 'Chat unassigned.';
        },
      );
      expect(find.text('Priya'), findsOneWidget);
      await tester.tap(find.byTooltip('Unassign Priya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Unassign Priya?'), findsOneWidget);
      expect(done, isEmpty);
      await tester.tap(find.text('Unassign').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(done, ['c1']);
      expect(find.text('Priya'), findsNothing);
      expect(find.text('919811111111'), findsOneWidget);
      expect(find.text('Chat unassigned.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Cancel leaves the chat where it is', (tester) async {
      var called = false;
      await open(
        tester,
        unassign: (id) async {
          called = true;
          return '';
        },
      );
      await tester.tap(find.byTooltip('Unassign Priya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(called, isFalse);
      expect(find.text('Priya'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a failed unassign keeps the chat and says why', (
      tester,
    ) async {
      await open(tester, unassign: (id) async => throw StateError('offline'));
      await tester.tap(find.byTooltip('Unassign Priya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Unassign').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Priya'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
