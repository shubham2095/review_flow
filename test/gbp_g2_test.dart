import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/business_profile_screen.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/services/qr_share.dart';
import 'package:review_flow/widgets/highlights_editor.dart';
import 'package:review_flow/widgets/review_share_card.dart';

import 'test_helpers.dart';

Map<String, dynamic> _profileJson({
  String reviewUrl = 'https://g.page/r/abc/review',
  Map<String, dynamic> attributes = const {
    'Parking': ['Free parking'],
  },
  String description = 'We fix teeth.',
}) => {
  'id': 'loc-1',
  'name': 'Smile Dental',
  'category': 'Dentist',
  'description': description,
  'phone': '+91 98765 43210',
  'website': 'https://smile.in',
  'address': 'Noida',
  'service_area': ['Noida'],
  'labels': ['dentist'],
  'opening_date': '',
  'review_url': reviewUrl,
  'attributes': attributes,
  'hours': [
    {'day': 'MONDAY', 'open': '10:00', 'close': '18:00', 'closed': false},
  ],
};

BusinessProfile _profile({
  String reviewUrl = 'https://g.page/r/abc/review',
  Map<String, dynamic> attributes = const {
    'Parking': ['Free parking'],
  },
  String description = 'We fix teeth.',
}) => BusinessProfile.fromJson(
  _profileJson(
    reviewUrl: reviewUrl,
    attributes: attributes,
    description: description,
  ),
);

ProfileBundle _bundle({
  BusinessProfile? profile,
  bool connected = true,
  List<String> groups = const ['From the business', 'Parking'],
}) => (profile: profile ?? _profile(), connected: connected, groups: groups);

void _tallView(WidgetTester tester) {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(420, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  tearDown(() => LocationStore.selectedId.value = null);

  group('the profile data', () {
    test('highlights are read by group, a profile without any is fine', () {
      final p = _profile();
      expect(p.attributes['Parking'], ['Free parking']);
      final none = BusinessProfile.fromJson({'name': 'x'});
      expect(none.attributes, isEmpty);
      expect(none.reviewUrl, '');
    });

    test('review share links carry the name and the link', () {
      final l = reviewShareLinks('https://g.page/r/abc/review', 'Smile Dental');
      expect(l.whatsapp.host, 'wa.me');
      expect(l.whatsapp.queryParameters['text'], contains('Smile Dental'));
      expect(
        l.whatsapp.queryParameters['text'],
        contains('https://g.page/r/abc/review'),
      );
      expect(l.email.scheme, 'mailto');
      expect(l.email.toString(), contains('Review%20Smile%20Dental'));
      expect(l.facebook.host, 'www.facebook.com');
      expect(l.facebook.queryParameters['u'], 'https://g.page/r/abc/review');
    });

    test('with no business name the message says "us"', () {
      final l = reviewShareLinks('https://x.in/r', '  ');
      expect(l.whatsapp.queryParameters['text'], contains('leave us a quick'));
    });
  });

  group('the review share card', () {
    Future<List<String>> open(
      WidgetTester tester,
      TextEditingController c, {
      List<Uri>? opened,
      List<String>? qr,
      String? error,
    }) async {
      _tallView(tester);
      final messages = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReviewShareCard(
                controller: c,
                businessName: () => 'Smile Dental',
                errorText: error,
                onMessage: messages.add,
                openLink: (u) async {
                  opened?.add(u);
                  return true;
                },
                shareQr: (u) async => qr?.add(u),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      return messages;
    }

    testWidgets('a link gives share buttons and a QR code', (tester) async {
      final c = TextEditingController(text: 'https://g.page/r/abc/review');
      addTearDown(c.dispose);
      final opened = <Uri>[];
      final qr = <String>[];
      await open(tester, c, opened: opened, qr: qr);
      expect(find.text('WhatsApp'), findsOneWidget);
      await tester.tap(find.text('WhatsApp'));
      await tester.tap(find.text('Email'));
      await tester.tap(find.text('Facebook'));
      expect(opened.map((u) => u.scheme), ['https', 'mailto', 'https']);
      await tester.tap(find.text('Share QR code'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(qr, ['https://g.page/r/abc/review']);
    });

    testWidgets('no link: asks for one, no share buttons', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await open(tester, c);
      expect(find.text('WhatsApp'), findsNothing);
      expect(find.text('Share QR code'), findsNothing);
      expect(find.textContaining('Add your review link'), findsOneWidget);
    });

    testWidgets('typing a link turns the buttons on at once', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await open(tester, c);
      await tester.enterText(find.byType(TextField), 'not a link');
      await tester.pump();
      expect(find.text('WhatsApp'), findsNothing);
      expect(find.textContaining('valid link'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'https://g.page/r/x');
      await tester.pump();
      expect(find.text('WhatsApp'), findsOneWidget);
    });

    testWidgets('copy says so', (tester) async {
      final c = TextEditingController(text: 'https://g.page/r/abc/review');
      addTearDown(c.dispose);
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
      final messages = await open(tester, c);
      await tester.tap(find.text('Copy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(messages, ['Review link copied']);
    });

    testWidgets('a QR that cannot be prepared says why', (tester) async {
      _tallView(tester);
      final c = TextEditingController(text: 'https://g.page/r/abc/review');
      addTearDown(c.dispose);
      final messages = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReviewShareCard(
                controller: c,
                businessName: () => 'x',
                onMessage: messages.add,
                shareQr: (u) async => throw StateError('no'),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Share QR code'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(messages, hasLength(1));
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = TextEditingController(text: 'https://g.page/r/abc/review');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReviewShareCard(
                controller: c,
                businessName: () => 'Smile Dental',
                onMessage: (_) {},
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      expectNoRealErrors(tester);
    });
  });

  group('the highlights editor', () {
    testWidgets('adds, ignores doubles, removes', (tester) async {
      ignoreFontErrors();
      var items = <String>['Free parking'];
      late StateSetter set;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                return HighlightsEditor(
                  label: 'Parking',
                  items: items,
                  onChanged: (v) => set(() => items = v),
                );
              },
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Street parking');
      await tester.tap(find.byTooltip('Add to Parking'));
      await tester.pump();
      expect(items, ['Free parking', 'Street parking']);
      await tester.enterText(find.byType(TextField), 'free PARKING');
      await tester.tap(find.byTooltip('Add to Parking'));
      await tester.pump();
      expect(items, hasLength(2));
      await tester.tap(find.byTooltip('Remove Free parking'));
      await tester.pump();
      expect(items, ['Street parking']);
    });
  });

  group('the Business Info screen', () {
    Future<void> openScreen(
      WidgetTester tester, {
      Future<ProfileBundle> Function(String?)? load,
      Future<({BusinessProfile profile, bool syncedToGoogle, String message})>
      Function(String?, Map<String, dynamic>)?
      save,
      Future<AutoSetupResult> Function(String?)? autoSetup,
    }) async {
      _tallView(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: BusinessProfileScreen(
            load: load ?? (loc) async => _bundle(),
            save:
                save ??
                (loc, body) async =>
                    (profile: _profile(), syncedToGoogle: false, message: ''),
            autoSetup: autoSetup,
            siteLoad: (loc) async => null,
          ),
        ),
      );
      await _settle(tester);
    }

    testWidgets('says whether Google is connected', (tester) async {
      await openScreen(tester);
      expect(find.textContaining('Connected to Google'), findsOneWidget);
    });

    testWidgets('and when it is not', (tester) async {
      await openScreen(tester, load: (loc) async => _bundle(connected: false));
      expect(find.textContaining('Not connected to Google'), findsOneWidget);
    });

    testWidgets('shows the review card and the highlight groups', (
      tester,
    ) async {
      await openScreen(tester);
      expect(find.text('Get more reviews'), findsOneWidget);
      expect(find.text('Highlights'), findsOneWidget);
      expect(find.text('From the business'), findsOneWidget);
      expect(find.text('Free parking'), findsOneWidget);
    });

    testWidgets('a new review link is saved with the other changes', (
      tester,
    ) async {
      final saved = <Map<String, dynamic>>[];
      await openScreen(
        tester,
        save: (loc, body) async {
          saved.add(body);
          return (
            profile: _profile(),
            syncedToGoogle: false,
            message: 'Saved.',
          );
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'https://g.page/r/abc/review'),
        'https://g.page/r/new/review',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single, {'review_url': 'https://g.page/r/new/review'});
    });

    testWidgets('a wrong review link stops the save', (tester) async {
      final saved = <Map<String, dynamic>>[];
      await openScreen(
        tester,
        save: (loc, body) async {
          saved.add(body);
          return (profile: _profile(), syncedToGoogle: false, message: '');
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'https://g.page/r/abc/review'),
        'not a link',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      expect(saved, isEmpty);
      expect(find.textContaining('valid link'), findsWidgets);
    });

    testWidgets('a new highlight is saved with its group', (tester) async {
      final saved = <Map<String, dynamic>>[];
      await openScreen(
        tester,
        save: (loc, body) async {
          saved.add(body);
          return (profile: _profile(), syncedToGoogle: false, message: '');
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Add a parking highlight'),
        'Valet',
      );
      await tester.tap(find.byTooltip('Add to Parking'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single, {
        'attributes': {
          'Parking': ['Free parking', 'Valet'],
        },
      });
    });

    testWidgets('AI auto-setup asks first, then fills in the new profile', (
      tester,
    ) async {
      final asked = <String?>[];
      await openScreen(
        tester,
        autoSetup: (loc) async {
          asked.add(loc);
          return (
            profile: _profile(description: 'Fresh AI text.'),
            changed: ['description'],
            syncedToGoogle: false,
            message: 'AI regenerated your profile (description).',
            credits: 9,
          );
        },
      );
      await tester.ensureVisible(find.text('Auto-setup my profile'));
      await tester.tap(find.text('Auto-setup my profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Let AI set up your profile?'), findsOneWidget);
      expect(asked, isEmpty);
      await tester.tap(find.text('Set it up'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(asked, [null]);
      expect(find.text('Fresh AI text.'), findsOneWidget);
      expect(
        find.text('AI regenerated your profile (description).'),
        findsOneWidget,
      );
    });

    testWidgets('Not now leaves everything as it was', (tester) async {
      var ran = false;
      await openScreen(
        tester,
        autoSetup: (loc) async {
          ran = true;
          throw StateError('no');
        },
      );
      await tester.ensureVisible(find.text('Auto-setup my profile'));
      await tester.tap(find.text('Auto-setup my profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Not now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ran, isFalse);
    });

    testWidgets('unsaved edits are named in the warning', (tester) async {
      await openScreen(tester, autoSetup: (loc) async => throw StateError('x'));
      await tester.enterText(
        find.widgetWithText(TextField, 'https://g.page/r/abc/review'),
        'https://g.page/r/other',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Auto-setup my profile'));
      await tester.tap(find.text('Auto-setup my profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('not saved yet'), findsWidgets);
      expect(find.textContaining('will be lost'), findsOneWidget);
    });

    testWidgets('when AI cannot run, the server message is shown', (
      tester,
    ) async {
      await openScreen(
        tester,
        autoSetup: (loc) async => throw StateError('no provider'),
      );
      await tester.ensureVisible(find.text('Auto-setup my profile'));
      await tester.tap(find.text('Auto-setup my profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Set it up'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
