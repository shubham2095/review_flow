import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/models/admin_models.dart';
import 'package:review_flow/models/admin_team_models.dart';
import 'package:review_flow/screens/admin_api_keys_screen.dart';
import 'package:review_flow/screens/automation_screen.dart';
import 'package:review_flow/screens/support_screen.dart';
import 'package:review_flow/services/api_service.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/services/share_file.dart';
import 'package:review_flow/widgets/brand_kit_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

void _view(WidgetTester tester, {Size size = const Size(420, 2600)}) {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AutomationData _auto({String logo = '', String tagline = 'Server tagline'}) =>
    AutomationData.fromJson({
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
      'has_location': true,
      'brand': {'logo_url': logo, 'tagline': tagline},
      'review_url': 'https://g.page/r/abc',
      'assist_url': null,
      'assist_url_preview': 'https://eydia.in/review/shop',
    });

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationStore.selectedId.value = null;
  });
  tearDown(() => LocationStore.selectedId.value = null);

  testWidgets('bug 13: a new logo does not wipe what is being typed', (
    tester,
  ) async {
    _view(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutomationScreen(
            load: (loc) async => _auto(),
            save: (body, loc) async => _auto(logo: 'https://x/new.png'),
            pickLogo: () async => PickedLogo(Uint8List.fromList([1]), 'l.png'),
            uploadLogo: (l) async => (url: 'https://x/new.png', path: 'p'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final tagline = find.widgetWithText(TextField, 'Server tagline');
    expect(tagline, findsOneWidget);
    await tester.enterText(tagline, 'Half typed offer');
    await tester.ensureVisible(find.text('Upload logo'));
    await tester.tap(find.text('Upload logo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.widgetWithText(TextField, 'Half typed offer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  group('bug 14: a CSV opens in Excel with Hindi names', () {
    test('a byte order mark goes in front, once', () {
      expect(withCsvBom('a,b\n'), '\uFEFFa,b\n');
      expect(withCsvBom('\uFEFFa,b\n'), '\uFEFFa,b\n');
      final bytes = utf8.encode(withCsvBom('नाम'));
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    });
  });

  group('bug 15: the new API key is shown before the list reloads', () {
    testWidgets('the dialog does not wait for the list', (tester) async {
      _view(tester, size: const Size(900, 2000));
      var loads = 0;
      final slow = <Future<List<ApiKeyItem>>>[];
      final actions = ApiKeyActions(
        load: () {
          loads++;
          if (loads == 1) return Future.value(<ApiKeyItem>[]);
          // The second read (after creating) never comes back in this test.
          final never = Future<List<ApiKeyItem>>.delayed(
            const Duration(hours: 1),
            () => <ApiKeyItem>[],
          );
          slow.add(never);
          return never;
        },
        companies: () async => [
          AdminCompany.fromJson({
            'id': 'c1',
            'name': 'Shine Salon',
            'status': 'active',
            'owner_email': 'asha@example.com',
          }),
        ],
        create: (name, id) async =>
            const NewApiKey(key: '12|SECRETKEYVALUE', company: 'Shine Salon'),
        revoke: (id) async {},
      );
      await tester.pumpWidget(
        MaterialApp(home: AdminApiKeysScreen(actions: actions)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('New API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(
        find.textContaining('Shine Salon (asha@example.com)').last,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Key name'),
        'Their CRM',
      );
      await tester.tap(find.text('Generate key'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('12|SECRETKEYVALUE'), findsOneWidget);
      expect(loads, 1);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(loads, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(hours: 2));
    });
  });

  group('bug 16: Support says when a search or filter cannot load', () {
    testWidgets('a toast appears while tickets are on screen', (tester) async {
      _view(tester, size: const Size(800, 2400));
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SupportScreen(
            actions: SupportActions(
              list: ({String? status, String search = '', int page = 1}) async {
                calls++;
                if (calls > 1) throw const SocketException('offline');
                return TicketPage.fromJson({
                  'tickets': [
                    {
                      'id': 'u1',
                      'ticket_id': 'TKT-1',
                      'subject': 'Printer broke',
                      'description': 'd',
                      'priority': 'medium',
                      'status': 'open',
                      'category': 'technical',
                      'created_at': '2026-12-10T10:00:00Z',
                    },
                  ],
                  'meta': {'current_page': 1, 'last_page': 1, 'total': 1},
                });
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Printer broke'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'printer');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 2);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('internet'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('bug 17: an answer that is not JSON is not an empty answer', () {
    final store = <String, String>{'eydia_jwt': 'token'};
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );

    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final args = (call.arguments as Map?) ?? {};
            if (call.method == 'read') return store[args['key']];
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<Object?> post(http.Response r) => http.runWithClient(() async {
      try {
        return await ApiService.instance.post('/things');
      } catch (e) {
        return e;
      }
    }, () => MockClient((_) async => r));

    test('an HTML page with status 200 is an error', () async {
      final r = await post(http.Response('<html>Wi-Fi login</html>', 200));
      expect(r, isA<ApiException>());
      expect((r as ApiException).code, 'bad_response');
      // Saved data is a fair stand-in for it.
      expect(r.isUnreachable, isTrue);
    });

    test('an empty body is still fine', () async {
      expect(await post(http.Response('', 200)), isA<Map>());
    });

    test('real JSON is still fine', () async {
      final r = await post(
        http.Response(
          jsonEncode({
            'success': true,
            'data': {'ok': 1},
          }),
          200,
        ),
      );
      expect(r, {'ok': 1});
    });

    test('an HTML error page is still the usual error', () async {
      final r = await post(http.Response('<html>oops</html>', 502));
      expect((r as ApiException).statusCode, 502);
      expect(r.code, isNot('bad_response'));
    });
  });

  test('bug 18: Android does not back up the phone data', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
  });
}
