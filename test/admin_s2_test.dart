import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/admin_models.dart';
import 'package:review_flow/screens/admin_settings_screen.dart';
import 'package:review_flow/screens/admin_site_tab.dart';

import 'test_helpers.dart';

Map<String, dynamic> _siteJson() => {
  'email': 'hello@eydia.in',
  'phone': '+91 93119 15615',
  'whatsapp': '919311915615',
  'address': 'Nehru Place, New Delhi',
  'facebook': 'https://facebook.com/eydia',
  'instagram': null,
  'youtube': null,
  'linkedin': null,
  'ratings': {
    'app_store': {'score': '4.8', 'count': '247 ratings'},
    'google_play': {'score': '4.6', 'count': '676 ratings'},
  },
};

Map<String, dynamic> _aiJson({double? balance, String openai = ''}) => {
  'is_active': true,
  'active_provider': 'openai',
  'effective_provider': 'openai',
  'providers': {
    'gemini': {
      'has_key': true,
      'key_source': 'saved',
      'key_last4': '1111',
      'model': 'gemini-2.5-flash',
      'model_default': 'gemini-2.5-flash',
      'balance': balance,
    },
    'anthropic': {
      'has_key': false,
      'key_source': 'none',
      'model': 'claude',
      'model_default': 'claude',
      'balance': null,
    },
    'openai': {
      'has_key': true,
      'key_source': 'saved',
      'key_last4': '2222',
      'model': 'gpt-4o',
      'model_default': 'gpt-4o',
      'balance': 12.5,
    },
  },
  'gemini_image_model': 'gemini-2.5-flash-image',
  'openai_image_model': openai,
  'openai_image_models': ['gpt-image-1', 'dall-e-3'],
  'can_generate_images': true,
};

InvoiceSettings _invoice() => InvoiceSettings(
  companyName: 'Eydia',
  address: 'Delhi',
  gstin: '',
  email: 'b@eydia.in',
  phone: '',
  taxDetails: '',
  invoicePrefix: 'INV',
  gstRate: 18,
);

class _Calls {
  final siteSaves = <SiteSettings>[];
  final aiSaves = <Map<String, dynamic>>[];
  final imageTests = <String>[];
  bool imageOk = true;
  Object? siteFail;
  double? balance = 50;
  String openai = 'gpt-image-1';

  SettingsActions get actions => SettingsActions(
    invoiceLoad: () async => _invoice(),
    invoiceSave: (_) async => _invoice(),
    aiLoad: () async =>
        AiSettingsData.fromJson(_aiJson(balance: balance, openai: openai)),
    aiSave: (b) async {
      aiSaves.add(b);
      return AiSettingsData.fromJson(_aiJson(balance: balance));
    },
    aiTest: (p) async => AiTestResult(ok: true, message: 'Working.'),
    aiTestImage: (p) async {
      imageTests.add(p);
      return AiTestResult(
        ok: imageOk,
        message: imageOk ? 'Image making works. Model m.' : 'No image key.',
      );
    },
  );

  Future<SiteSettings> siteLoad() async => SiteSettings.fromJson(_siteJson());

  Future<SiteSettings> siteSave(SiteSettings s) async {
    if (siteFail != null) throw siteFail!;
    siteSaves.add(s);
    return s;
  }
}

Future<void> _open(WidgetTester tester, _Calls calls, {int tab = 0}) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: AdminSettingsScreen(
        actions: calls.actions,
        siteLoad: calls.siteLoad,
        siteSave: calls.siteSave,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  if (tab == 1) {
    await tester.tap(find.text('Website'));
  } else if (tab == 2) {
    await tester.tap(find.text('AI provider'));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _field(String label) => find.widgetWithText(TextField, label);

void main() {
  group('website details data', () {
    test('reads the contact details and the four ratings', () {
      final s = SiteSettings.fromJson(_siteJson());
      expect(s.email, 'hello@eydia.in');
      expect(s.instagram, '');
      expect(s.ratings['app_store']!.count, '247 ratings');
      // A platform the server did not send keeps its default.
      expect(s.ratings['trustpilot']!.score, '4.6');
      expect(s.ratings.keys.length, 4);
    });

    test('blank texts go to the server as null, ratings are trimmed', () {
      final json = SiteSettings(
        email: ' a@b.co ',
        phone: '',
        ratings: const {'google': SiteRating(' 4.9 ', '10 reviews')},
      ).toJson();
      expect(json['email'], 'a@b.co');
      expect(json['phone'], isNull);
      expect((json['ratings'] as Map)['google'], {
        'score': '4.9',
        'count': '10 reviews',
      });
    });

    test('AI settings read balance and the OpenAI image model', () {
      final d = AiSettingsData.fromJson(
        _aiJson(balance: 7, openai: 'dall-e-3'),
      );
      expect(d.providers.firstWhere((p) => p.key == 'gemini').balance, 7);
      expect(
        d.providers.firstWhere((p) => p.key == 'anthropic').balance,
        isNull,
      );
      expect(d.openaiImageModel, 'dall-e-3');
      expect(d.openaiImageModels, ['gpt-image-1', 'dall-e-3']);
    });
  });

  group('website tab', () {
    testWidgets('shows what the server has', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 1);
      expect(
        tester.widget<TextField>(_field('Email')).controller!.text,
        'hello@eydia.in',
      );
      expect(find.text('App Store'), findsOneWidget);
      expect(find.text('Trustpilot'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('saves what was changed', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 1);
      await tester.enterText(_field('Phone'), '+91 99999 00000');
      await tester.enterText(
        _field('Instagram link'),
        'https://instagram.com/x',
      );
      await tester.ensureVisible(find.text('Save website details'));
      await tester.tap(find.text('Save website details'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.siteSaves, hasLength(1));
      final s = calls.siteSaves.single;
      expect(s.phone, '+91 99999 00000');
      expect(s.instagram, 'https://instagram.com/x');
      expect(s.ratings['app_store']!.score, '4.8');
      expect(find.textContaining('Website details saved'), findsOneWidget);
    });

    testWidgets('WhatsApp takes digits only', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 1);
      await tester.enterText(_field('WhatsApp number'), '+91 98-76');
      expect(
        tester.widget<TextField>(_field('WhatsApp number')).controller!.text,
        '919876',
      );
    });

    testWidgets('refuses a bad email, a link without http and a bad score', (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 1);
      await tester.enterText(_field('Email'), 'nope');
      await tester.enterText(_field('Facebook link'), 'facebook.com/x');
      await tester.enterText(_field('Score').first, '9');
      await tester.ensureVisible(find.text('Save website details'));
      await tester.tap(find.text('Save website details'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Start with http:// or https://'), findsOneWidget);
      expect(find.text('A number from 0 to 5.'), findsOneWidget);
      expect(calls.siteSaves, isEmpty);
    });

    testWidgets('clearing a link saves it as empty', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 1);
      await tester.enterText(_field('Facebook link'), '');
      await tester.ensureVisible(find.text('Save website details'));
      await tester.tap(find.text('Save website details'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.siteSaves.single.toJson()['facebook'], isNull);
    });

    testWidgets('a server problem is shown', (tester) async {
      final calls = _Calls()..siteFail = Exception('boom');
      await _open(tester, calls, tab: 1);
      await tester.ensureVisible(find.text('Save website details'));
      await tester.tap(find.text('Save website details'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.siteSaves, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('fits a small phone with big text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = _Calls();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 700),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: AdminSiteTab(load: calls.siteLoad, save: calls.siteSave),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expectNoRealErrors(tester);
    });
  });

  group('AI provider tab', () {
    testWidgets('balance shows and is saved, blank is sent as nothing', (
      tester,
    ) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 2);
      final balances = find.widgetWithText(TextField, 'Balance loaded (USD)');
      expect(balances, findsNWidgets(3));
      expect(tester.widget<TextField>(balances.at(0)).controller!.text, '50');
      expect(tester.widget<TextField>(balances.at(2)).controller!.text, '12.5');
      await tester.enterText(balances.at(0), '75.5');
      await tester.ensureVisible(find.text('Save AI settings'));
      await tester.tap(find.text('Save AI settings'));
      await tester.pump(const Duration(milliseconds: 300));
      final body = calls.aiSaves.single;
      expect(body['gemini_balance'], 75.5);
      expect(body['anthropic_balance'], isNull);
      expect(body.containsKey('anthropic_balance'), isTrue);
      expect(body['openai_balance'], 12.5);
      expect(body['openai_image_model'], 'gpt-image-1');
    });

    testWidgets('a bad balance is refused before saving', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 2);
      final balances = find.widgetWithText(TextField, 'Balance loaded (USD)');
      await tester.enterText(balances.at(1), '1.2.3');
      await tester.ensureVisible(find.text('Save AI settings'));
      await tester.tap(find.text('Save AI settings'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.aiSaves, isEmpty);
      expect(find.textContaining('must be a number'), findsOneWidget);
    });

    testWidgets('an OpenAI image model suggestion fills the field', (
      tester,
    ) async {
      final calls = _Calls()..openai = '';
      await _open(tester, calls, tab: 2);
      await tester.ensureVisible(find.text('dall-e-3'));
      await tester.tap(find.text('dall-e-3'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save AI settings'));
      await tester.tap(find.text('Save AI settings'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.aiSaves.single['openai_image_model'], 'dall-e-3');
    });

    testWidgets('test image making works and reports', (tester) async {
      final calls = _Calls();
      await _open(tester, calls, tab: 2);
      expect(find.text('Test image making'), findsNWidgets(2));
      await tester.ensureVisible(find.text('Test image making').last);
      await tester.tap(find.text('Test image making').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.imageTests, ['openai']);
      expect(find.text('Image making works'), findsOneWidget);
      expect(find.text('Image making works. Model m.'), findsOneWidget);
    });

    testWidgets('a failed image test says why', (tester) async {
      final calls = _Calls()..imageOk = false;
      await _open(tester, calls, tab: 2);
      await tester.ensureVisible(find.text('Test image making').first);
      await tester.tap(find.text('Test image making').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.imageTests, ['gemini']);
      expect(find.text('Test failed'), findsOneWidget);
      expect(find.text('No image key.'), findsOneWidget);
    });
  });

  testWidgets('the three tabs switch on a small phone', (tester) async {
    ignoreFontErrors();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = _Calls();
    await tester.pumpWidget(
      MaterialApp(
        home: AdminSettingsScreen(
          actions: calls.actions,
          siteLoad: calls.siteLoad,
          siteSave: calls.siteSave,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Invoice details'), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    expectNoRealErrors(tester);
  });
}
