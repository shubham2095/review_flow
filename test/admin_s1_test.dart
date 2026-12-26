import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/admin_models.dart';
import 'package:review_flow/screens/admin_companies_screen.dart';
import 'package:review_flow/services/admin_service.dart';

import 'test_helpers.dart';

Map<String, dynamic> _json({
  String id = 'c1',
  String name = 'Shine Salon',
  String? planId = 'p1',
  Object? override,
  Object? effective = 5,
  bool lead = false,
}) => {
  'id': id,
  'name': name,
  'status': 'active',
  'users_count': 2,
  'owner_name': 'Asha',
  'owner_email': 'asha@example.com',
  'plan_id': planId,
  'plan_name': planId == null ? null : 'Growth',
  'agents_used': 1,
  'agents_limit': 3,
  'location_limit_override': override,
  'location_limit_effective': effective,
  'lead_flow_enabled': lead,
};

class _Calls {
  List<Map<String, dynamic>> rows = [_json()];
  final plans = [AdminPlanOption('p1', 'Growth'), AdminPlanOption('p2', 'Pro')];
  final planCalls = <String>[];
  final limitCalls = <Object?>[];
  final leadCalls = <bool>[];
  Object? failWith;

  CompanyActions get actions => CompanyActions(
    load: () async =>
        (companies: rows.map(AdminCompany.fromJson).toList(), plans: plans),
    assignPlan: (id, planId, {months}) async {
      if (failWith != null) throw failWith!;
      planCalls.add('$id|$planId|$months');
    },
    setLocationLimit: (id, limit) async {
      if (failWith != null) throw failWith!;
      limitCalls.add(limit);
      return (override: null, effective: 5);
    },
    setLeadFlow: (id, enabled) async {
      leadCalls.add(enabled);
      return enabled ? 'Lead on.' : 'Lead off.';
    },
  );
}

Future<void> _open(WidgetTester tester, _Calls calls) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: AdminCompaniesScreen(actions: calls.actions)),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

final _numberField = find.descendant(
  of: find.byType(LocationLimitSheet),
  matching: find.byType(TextField),
);

Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.byType(PopupMenuButton<String>).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  group('company data', () {
    test('reads the location limit and the lead switch', () {
      final c = AdminCompany.fromJson(
        _json(override: 8, effective: 8, lead: true),
      );
      expect(c.locationLimitOverride, 8);
      expect(c.locationLimitEffective, 8);
      expect(c.hasCustomLocationLimit, isTrue);
      expect(c.leadFlowEnabled, isTrue);
      expect(c.locationLimitLabel, '8 locations');
    });

    test('no override means the plan decides', () {
      final c = AdminCompany.fromJson(_json());
      expect(c.hasCustomLocationLimit, isFalse);
      expect(c.leadFlowEnabled, isFalse);
      expect(c.locationLimitLabel, '5 locations');
    });

    test('null or negative limit is unlimited, one is singular', () {
      expect(
        AdminCompany.fromJson(_json(effective: null)).locationLimitLabel,
        'Unlimited locations',
      );
      expect(
        AdminCompany.fromJson(
          _json(override: -1, effective: -1),
        ).locationLimitLabel,
        'Unlimited locations',
      );
      expect(
        AdminCompany.fromJson(_json(effective: 1)).locationLimitLabel,
        '1 location',
      );
      expect(
        AdminCompany.fromJson(_json(override: -1)).hasCustomLocationLimit,
        isTrue,
      );
    });
  });

  group('companies list', () {
    testWidgets('shows the limit, custom marker and lead switch', (
      tester,
    ) async {
      final calls = _Calls()
        ..rows = [
          _json(override: 8, effective: 8, lead: true),
          _json(id: 'c2', name: 'Other Co'),
        ];
      await _open(tester, calls);
      expect(find.text('8 locations (custom)'), findsOneWidget);
      expect(find.text('5 locations'), findsOneWidget);
      expect(find.text('Lead Automation on'), findsOneWidget);
    });

    testWidgets('location limit: use a number', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Location limit');
      expect(
        find.text('Right now: 5 locations, from the plan.'),
        findsOneWidget,
      );
      await tester.tap(find.text('A number'));
      await tester.pump();
      await tester.enterText(_numberField, '12');
      await tester.tap(find.text('Save limit'));
      await tester.pumpAndSettle();
      expect(calls.limitCalls, [12]);
      expectNoRealErrors(tester);
    });

    testWidgets('location limit: unlimited', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Location limit');
      await tester.tap(find.text('Unlimited'));
      await tester.pump();
      await tester.tap(find.text('Save limit'));
      await tester.pumpAndSettle();
      expect(calls.limitCalls, ['unlimited']);
    });

    testWidgets('location limit: back to the plan clears it', (tester) async {
      final calls = _Calls()..rows = [_json(override: 8, effective: 8)];
      await _open(tester, calls);
      await _menu(tester, 'Location limit');
      expect(find.text('Right now: 8 locations, set by you.'), findsOneWidget);
      expect(_numberField, findsOneWidget);
      expect(tester.widget<TextField>(_numberField).controller!.text, '8');
      await tester.tap(find.text("Use the plan's limit"));
      await tester.pump();
      await tester.tap(find.text('Save limit'));
      await tester.pumpAndSettle();
      expect(calls.limitCalls, [null]);
    });

    testWidgets('location limit: an empty number is refused', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Location limit');
      await tester.tap(find.text('A number'));
      await tester.pump();
      await tester.tap(find.text('Save limit'));
      await tester.pump();
      expect(
        find.text('Enter a whole number from 0 to 100000.'),
        findsOneWidget,
      );
      expect(calls.limitCalls, isEmpty);
      await tester.enterText(_numberField, '100001');
      await tester.tap(find.text('Save limit'));
      await tester.pump();
      expect(calls.limitCalls, isEmpty);
    });

    testWidgets('zero is a real limit', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Location limit');
      await tester.tap(find.text('A number'));
      await tester.pump();
      await tester.enterText(_numberField, '0');
      await tester.tap(find.text('Save limit'));
      await tester.pumpAndSettle();
      expect(calls.limitCalls, [0]);
    });

    testWidgets('lead automation turns on from the menu', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Turn Lead Automation on');
      expect(calls.leadCalls, [true]);
      expect(find.text('Lead on.'), findsOneWidget);
    });

    testWidgets('lead automation turns off when it is on', (tester) async {
      final calls = _Calls()..rows = [_json(lead: true)];
      await _open(tester, calls);
      await _menu(tester, 'Turn Lead Automation off');
      expect(calls.leadCalls, [false]);
    });

    testWidgets('the details sheet has both new actions and rows', (
      tester,
    ) async {
      final calls = _Calls()..rows = [_json(override: 3, effective: 3)];
      await _open(tester, calls);
      await tester.tap(find.text('Shine Salon'));
      await tester.pumpAndSettle();
      expect(find.text('3 locations (set by you)'), findsOneWidget);
      expect(find.text('Lead Automation'), findsOneWidget);
      expect(find.text('Lead Automation: off'), findsOneWidget);
      await tester.tap(find.text('Location limit'));
      await tester.pumpAndSettle();
      expect(find.text('Save limit'), findsOneWidget);
    });
  });

  group('plan and duration', () {
    testWidgets("keeps the plan's own length unless one is picked", (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('Pro'));
      await tester.pumpAndSettle();
      // No duration sent: a yearly plan is not cut to 1 month.
      expect(calls.planCalls, ['c1|p2|null']);
      expect(find.text('Plan assigned'), findsOneWidget);
    });

    testWidgets('picks a longer duration', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('12 months'));
      await tester.pump();
      await tester.tap(find.text('Pro'));
      await tester.pumpAndSettle();
      expect(calls.planCalls, ['c1|p2|12']);
    });

    testWidgets('1 month can still be picked', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('1 month'));
      await tester.pump();
      await tester.tap(find.text('Pro'));
      await tester.pumpAndSettle();
      expect(calls.planCalls, ['c1|p2|1']);
    });

    testWidgets('removes the plan only after a confirmation', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('No plan (remove the plan)'));
      await tester.pumpAndSettle();
      expect(find.text('Remove the plan?'), findsOneWidget);
      expect(calls.planCalls, isEmpty);
      await tester.tap(find.text('Remove plan'));
      await tester.pumpAndSettle();
      expect(calls.planCalls, ['c1||null']);
      expect(find.text('Plan removed'), findsOneWidget);
    });

    testWidgets('Cancel keeps the plan', (tester) async {
      final calls = _Calls();
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('No plan (remove the plan)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls.planCalls, isEmpty);
      expect(find.text('Plan removed'), findsNothing);
    });

    testWidgets('no remove option for a company without a plan', (
      tester,
    ) async {
      final calls = _Calls()..rows = [_json(planId: null)];
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      expect(find.text('No plan (remove the plan)'), findsNothing);
      expect(find.text('Pro'), findsOneWidget);
    });

    testWidgets('a server error is shown and nothing breaks', (tester) async {
      final calls = _Calls()..failWith = Exception('boom');
      await _open(tester, calls);
      await _menu(tester, 'Change plan');
      await tester.tap(find.text('Pro'));
      await tester.pumpAndSettle();
      expect(calls.planCalls, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('sheet fits a small phone with big text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: LocationLimitSheet(
                company: AdminCompany.fromJson(_json(override: 4)),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expectNoRealErrors(tester);
    });
  });

  group('service', () {
    test('AdminService exposes the new calls', () {
      expect(AdminService.setLocationLimit, isA<Function>());
      expect(AdminService.setLeadFlow, isA<Function>());
    });
  });
}
