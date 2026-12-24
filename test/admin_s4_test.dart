import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/admin_models.dart';
import 'package:review_flow/models/admin_team_models.dart';
import 'package:review_flow/screens/admin_api_keys_screen.dart';
import 'package:review_flow/screens/admin_bdm_screen.dart';
import 'package:review_flow/services/api_service.dart';

import 'test_helpers.dart';

Map<String, dynamic> _bdm({
  String id = 'b1',
  String name = 'Ravi Kumar',
  String status = 'active',
  String? login,
}) => {
  'id': id,
  'name': name,
  'email': 'ravi@eydia.ai',
  'phone': '+91 98765 43210',
  'status': status,
  'last_login_at': login,
  'created_at': '2026-12-01T10:00:00Z',
};

class _BdmCalls {
  List<Map<String, dynamic>> rows = [_bdm()];
  final saves = <(String?, Map<String, dynamic>)>[];
  final deletes = <String>[];
  Object? failWith;

  BdmActions get actions => BdmActions(
    load: () async => rows.map(BdmUser.fromJson).toList(),
    save: (id, body) async {
      if (failWith != null) throw failWith!;
      saves.add((id, body));
    },
    delete: (id) async => deletes.add(id),
  );
}

Future<void> _open(WidgetTester tester, Widget screen, {Size? size}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size ?? const Size(900, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _menu(WidgetTester tester, String tooltip, String item) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

class _KeyCalls {
  List<ApiKeyItem> keys = [
    ApiKeyItem(
      id: 7,
      name: 'Their CRM',
      company: 'Shine Salon',
      masked: 'eydia_••••ab12',
      createdAt: DateTime(2026, 12, 1, 10),
    ),
  ];
  final created = <(String, String)>[];
  final revoked = <int>[];
  Object? createFail;
  Object? companiesFail;
  List<AdminCompany> companies = [
    AdminCompany.fromJson({
      'id': 'c1',
      'name': 'Shine Salon',
      'status': 'active',
      'owner_email': 'asha@example.com',
    }),
    AdminCompany.fromJson({
      'id': 'c2',
      'name': 'Other Co',
      'status': 'active',
      'owner_email': '',
    }),
  ];

  ApiKeyActions get actions => ApiKeyActions(
    load: () async => keys,
    companies: () async {
      if (companiesFail != null) throw companiesFail!;
      return companies;
    },
    create: (name, id) async {
      if (createFail != null) throw createFail!;
      created.add((name, id));
      return const NewApiKey(key: '12|SECRETKEYVALUE', company: 'Shine Salon');
    },
    revoke: (id) async => revoked.add(id),
  );
}

void main() {
  group('data', () {
    test('BDM reads status and last login', () {
      final b = BdmUser.fromJson(
        _bdm(status: 'disabled', login: '2026-12-02T08:00:00Z'),
      );
      expect(b.isActive, isFalse);
      expect(b.lastLoginAt, isNotNull);
      expect(BdmUser.fromJson(_bdm()).lastLoginAt, isNull);
      expect(
        BdmUser.fromJson({'id': 'x', 'name': 'n', 'email': 'e'}).isActive,
        isTrue,
      );
    });

    test('API key reads the masked hint and never-used', () {
      final k = ApiKeyItem.fromJson({
        'id': 3,
        'name': 'Zapier',
        'company': 'Shine',
        'masked': 'eydia_••••1234',
        'last_used_at': null,
      });
      expect(k.id, 3);
      expect(k.lastUsedAt, isNull);
      expect(k.masked, 'eydia_••••1234');
    });

    test('the example commands use the given address', () {
      expect(crmBase('https://x.test/api/v1'), 'https://x.test/api/v1/crm');
      expect(
        crmPingExample('https://x.test/api/v1'),
        contains('https://x.test/api/v1/crm/ping'),
      );
      expect(
        crmSendExample('https://x.test/api/v1'),
        contains('/crm/messages'),
      );
    });
  });

  group('BDM team', () {
    testWidgets('lists the team with status and last login', (tester) async {
      final c = _BdmCalls()
        ..rows = [
          _bdm(login: '2026-12-02T08:00:00Z'),
          _bdm(id: 'b2', name: 'Asha', status: 'disabled'),
        ];
      await _open(tester, AdminBdmScreen(actions: c.actions));
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('DISABLED'), findsOneWidget);
      expect(find.text('Never signed in'), findsOneWidget);
      expect(find.textContaining('Last login'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('empty list says so', (tester) async {
      final c = _BdmCalls()..rows = [];
      await _open(tester, AdminBdmScreen(actions: c.actions));
      expect(find.text('No BDMs yet'), findsOneWidget);
    });

    testWidgets('add checks name, email and an 8 letter password', (
      tester,
    ) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await tester.tap(find.text('Add BDM'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create BDM login'));
      await tester.pump();
      expect(find.text('Enter the name.'), findsOneWidget);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('At least 8 characters.'), findsOneWidget);
      await tester.enterText(_field('Name'), 'New BDM');
      await tester.enterText(_field('Email (their login)'), 'new@eydia.ai');
      await tester.enterText(_field('Password'), 'short');
      await tester.tap(find.text('Create BDM login'));
      await tester.pump();
      expect(find.text('At least 8 characters.'), findsOneWidget);
      expect(c.saves, isEmpty);
    });

    testWidgets('adds a BDM', (tester) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await tester.tap(find.text('Add BDM'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('Name'), ' New BDM ');
      await tester.enterText(_field('Email (their login)'), 'new@eydia.ai');
      await tester.enterText(_field('Password'), 'longenough1');
      await tester.tap(find.text('Create BDM login'));
      await tester.pumpAndSettle();
      expect(c.saves, hasLength(1));
      expect(c.saves.single.$1, isNull);
      final body = c.saves.single.$2;
      expect(body['name'], 'New BDM');
      expect(body['email'], 'new@eydia.ai');
      expect(body['password'], 'longenough1');
      expect(body['phone'], isNull);
      expect(body.containsKey('status'), isFalse);
      expect(find.textContaining('BDM added'), findsOneWidget);
    });

    testWidgets('the password can be shown', (tester) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await tester.tap(find.text('Add BDM'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_field('Password')).obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(tester.widget<TextField>(_field('Password')).obscureText, isFalse);
    });

    testWidgets('edit keeps the password when left empty', (tester) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await _menu(tester, 'More for Ravi Kumar', 'Edit');
      await tester.enterText(_field('Phone (optional)'), '');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$1, 'b1');
      final body = c.saves.single.$2;
      expect(body.containsKey('password'), isFalse);
      expect(body['status'], 'active');
      expect(body['phone'], isNull);
    });

    testWidgets('edit can set a new password and turn the login off', (
      tester,
    ) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await _menu(tester, 'More for Ravi Kumar', 'Edit');
      await tester.enterText(
        _field('New password (leave empty to keep)'),
        'newpassword9',
      );
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$2['password'], 'newpassword9');
      expect(c.saves.single.$2['status'], 'disabled');
    });

    testWidgets('disable asks first', (tester) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await _menu(tester, 'More for Ravi Kumar', 'Disable login');
      expect(find.text('Disable Ravi Kumar?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.saves, isEmpty);
      await _menu(tester, 'More for Ravi Kumar', 'Disable login');
      await tester.tap(find.widgetWithText(FilledButton, 'Disable'));
      await tester.pumpAndSettle();
      expect(c.saves.single.$2, {'status': 'disabled'});
    });

    testWidgets('enable does not ask', (tester) async {
      final c = _BdmCalls()..rows = [_bdm(status: 'disabled')];
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await _menu(tester, 'More for Ravi Kumar', 'Enable login');
      expect(c.saves.single.$2, {'status': 'active'});
    });

    testWidgets('remove asks first', (tester) async {
      final c = _BdmCalls();
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await _menu(tester, 'More for Ravi Kumar', 'Remove');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(c.deletes, ['b1']);
    });

    testWidgets('a taken email stays in the form with the reason', (
      tester,
    ) async {
      final c = _BdmCalls()
        ..failWith = ApiException('The email has already been taken.');
      await _open(tester, AdminBdmScreen(actions: c.actions));
      await tester.tap(find.text('Add BDM'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('Name'), 'X');
      await tester.enterText(_field('Email (their login)'), 'x@eydia.ai');
      await tester.enterText(_field('Password'), 'longenough1');
      await tester.tap(find.text('Create BDM login'));
      await tester.pumpAndSettle();
      expect(find.text('The email has already been taken.'), findsOneWidget);
      expect(find.text('Add a BDM'), findsOneWidget);
    });

    testWidgets('form fits a small phone with big text', (tester) async {
      final c = _BdmCalls();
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
            child: AdminBdmScreen(actions: c.actions),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Add BDM'));
      await tester.pumpAndSettle();
      expectNoRealErrors(tester);
    });
  });

  group('API keys', () {
    testWidgets('lists keys with customer, hint and usage', (tester) async {
      final c = _KeyCalls();
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      expect(find.text('Shine Salon'), findsOneWidget);
      expect(find.textContaining('Their CRM'), findsOneWidget);
      expect(find.textContaining('eydia_••••ab12'), findsOneWidget);
      expect(find.text('Never used'), findsOneWidget);
      expect(find.text('How a customer uses their key'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('empty list still shows the instructions', (tester) async {
      final c = _KeyCalls()..keys = [];
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      expect(find.text('No API keys yet'), findsOneWidget);
      expect(find.text('How a customer uses their key'), findsOneWidget);
    });

    testWidgets('generating needs a customer and a name', (tester) async {
      final c = _KeyCalls();
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      await tester.tap(find.text('New API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate key'));
      await tester.pump();
      expect(find.text('Choose a customer.'), findsOneWidget);
      expect(find.text('Give the key a name.'), findsOneWidget);
      expect(c.created, isEmpty);
    });

    testWidgets('a new key is shown once and can be copied', (tester) async {
      final c = _KeyCalls();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      await tester.tap(find.text('New API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(
        find.textContaining('Shine Salon (asha@example.com)').last,
      );
      await tester.pumpAndSettle();
      await tester.enterText(_field('Key name'), ' Their CRM ');
      await tester.tap(find.text('Generate key'));
      await tester.pumpAndSettle();
      expect(c.created, [('Their CRM', 'c1')]);
      expect(find.text('New API key for Shine Salon'), findsOneWidget);
      expect(find.text('12|SECRETKEYVALUE'), findsOneWidget);

      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copied, '12|SECRETKEYVALUE');
      expect(find.text('Copied'), findsOneWidget);

      // Tapping outside does not close it.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('12|SECRETKEYVALUE'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('12|SECRETKEYVALUE'), findsNothing);
    });

    testWidgets('a limit message from the server shows in the form', (
      tester,
    ) async {
      final c = _KeyCalls()
        ..createFail = ApiException(
          'This customer already has the maximum number of API keys (20).',
        );
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      await tester.tap(find.text('New API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Other Co').last);
      await tester.pumpAndSettle();
      await tester.enterText(_field('Key name'), 'k');
      await tester.tap(find.text('Generate key'));
      await tester.pumpAndSettle();
      expect(find.textContaining('maximum number of API keys'), findsOneWidget);
    });

    testWidgets('customers that cannot load can be retried', (tester) async {
      final c = _KeyCalls()..companiesFail = ApiException('Offline');
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      await tester.tap(find.text('New API key'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load customers'), findsOneWidget);
      c.companiesFail = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Generate key'), findsOneWidget);
    });

    testWidgets('revoke asks first and then calls the server', (tester) async {
      final c = _KeyCalls();
      await _open(tester, AdminApiKeysScreen(actions: c.actions));
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      expect(find.text('Revoke "Their CRM"?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.revoked, isEmpty);
      await tester.tap(find.text('Revoke'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Revoke key'));
      await tester.pumpAndSettle();
      expect(c.revoked, [7]);
    });

    testWidgets('fits a small phone with big text', (tester) async {
      final c = _KeyCalls();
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
            child: AdminApiKeysScreen(actions: c.actions),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expectNoRealErrors(tester);
    });
  });
}
