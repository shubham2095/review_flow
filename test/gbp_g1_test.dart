import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/account_models.dart';
import 'package:review_flow/screens/automation_screen.dart';
import 'package:review_flow/services/brand_kit.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/widgets/brand_kit_card.dart';

import 'test_helpers.dart';

Map<String, dynamic> _json({
  bool replies = false,
  bool posts = false,
  bool photos = false,
  bool qr = false,
  bool hasLocation = true,
  int perWeek = 2,
  String tone = 'Friendly',
  Map<String, dynamic> brand = const {},
}) => {
  'automation': {
    'auto_review_replies': replies,
    'auto_posts': posts,
    'auto_photos': photos,
    'qr_review_assist': qr,
    'reply_tone': tone,
    'post_frequency_days': 3,
    'post_queue_target': 4,
    'posts_per_week': perWeek,
    'last_run_at': null,
  },
  'business': 'Shop',
  'has_location': hasLocation,
  'brand': brand,
  'review_url': 'https://g.page/r/abc',
  'assist_url': qr ? 'https://eydia.in/review/shop' : null,
  'assist_url_preview': 'https://eydia.in/review/shop',
};

AutomationData _data({
  bool replies = false,
  bool posts = false,
  bool photos = false,
  bool qr = false,
  bool hasLocation = true,
  int perWeek = 2,
  Map<String, dynamic> brand = const {},
}) => AutomationData.fromJson(
  _json(
    replies: replies,
    posts: posts,
    photos: photos,
    qr: qr,
    hasLocation: hasLocation,
    perWeek: perWeek,
    brand: brand,
  ),
);

Future<void> _view(
  WidgetTester tester, {
  Size size = const Size(420, 2600),
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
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

  group('brand kit colours and checks', () {
    test('a colour is read with or without #, short or long', () {
      expect(normalizeHex('e8622d'), '#E8622D');
      expect(normalizeHex('#e62'), '#EE6622');
      expect(normalizeHex(' #2160ef '), '#2160EF');
      expect(normalizeHex('#12345'), isNull);
      expect(normalizeHex('zzzzzz'), isNull);
      expect(normalizeHex(''), isNull);
    });

    test('a colour code becomes a colour', () {
      expect(colorFromHex('#FFFFFF'), const Color(0xFFFFFFFF));
      expect(colorFromHex('000'), const Color(0xFF000000));
      expect(colorFromHex('nope'), isNull);
    });

    test('everything on the form is optional, wrong things are named', () {
      String? p({
        String primary = '',
        String secondary = '',
        String email = '',
        String website = '',
      }) => brandKitProblem(
        primary: primary,
        secondary: secondary,
        email: email,
        website: website,
      );
      expect(p(), isNull);
      expect(p(primary: '#E8622D', email: 'a@b.in', website: 'b.in'), isNull);
      expect(p(primary: '#12'), contains('main colour'));
      expect(p(secondary: 'red'), contains('second colour'));
      expect(p(email: 'not an email'), contains('email'));
      expect(p(website: 'my site.com'), contains('website'));
    });

    test('the swatches are all real colours', () {
      for (final s in brandSwatches) {
        expect(normalizeHex(s), s);
      }
    });
  });

  group('automation data', () {
    test('posts per week comes from the server, or from the old cadence', () {
      expect(_data(perWeek: 5).settings.postsPerWeek, 5);
      final old = Map<String, dynamic>.from(_json());
      (old['automation'] as Map).remove('posts_per_week');
      (old['automation'] as Map)['post_frequency_days'] = 1;
      expect(AutomationData.fromJson(old).settings.postsPerWeek, 7);
      (old['automation'] as Map)['post_frequency_days'] = 7;
      expect(AutomationData.fromJson(old).settings.postsPerWeek, 1);
    });

    test('the brand kit is read, an empty one is empty', () {
      final d = _data(
        brand: {
          'logo_url': 'https://x/logo.png',
          'logo_path': 'gbp/2026/12/logo.png',
          'primary_color': '#112233',
          'tagline': 'Hello',
        },
      );
      expect(d.brand.logoUrl, 'https://x/logo.png');
      expect(d.brand.logoPath, 'gbp/2026/12/logo.png');
      expect(d.brand.primaryColor, '#112233');
      expect(d.brand.email, '');
      expect(_data().brand.logoUrl, '');
    });

    test('how many are on, and when Run now makes sense', () {
      expect(automationsOn(_data().settings), 0);
      expect(automationsOn(_data(replies: true, qr: true).settings), 2);
      expect(canRunNow(_data(posts: true).settings, true), isTrue);
      expect(canRunNow(_data(posts: true).settings, false), isFalse);
      // The QR page alone has nothing to run.
      expect(canRunNow(_data(qr: true).settings, true), isFalse);
      expect(canRunNow(_data().settings, true), isFalse);
    });
  });

  group('the automation screen', () {
    Future<void> open(
      WidgetTester tester, {
      required AutomationData data,
      Future<AutomationRun> Function(String?)? runNow,
      Future<AutomationData> Function(Map<String, dynamic>, String?)? save,
      Future<AutomationData> Function(String?)? load,
      Future<PickedLogo?> Function()? pickLogo,
      Future<({String url, String path})> Function(PickedLogo)? uploadLogo,
      double scale = 1,
      Size size = const Size(420, 2600),
    }) async {
      await _view(tester, size: size);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: Scaffold(
            body: AutomationScreen(
              load: load ?? (loc) async => data,
              save: save ?? (body, loc) async => data,
              runNow: runNow,
              pickLogo: pickLogo,
              uploadLogo: uploadLogo,
            ),
          ),
        ),
      );
      await _settle(tester);
    }

    testWidgets('says how many automations are on', (tester) async {
      await open(tester, data: _data(replies: true, qr: true));
      expect(find.text('2 of 4 automations on'), findsOneWidget);
    });

    testWidgets('Run now asks first, then runs and shows the answer', (
      tester,
    ) async {
      final ran = <String?>[];
      await open(
        tester,
        data: _data(posts: true),
        runNow: (loc) async {
          ran.add(loc);
          return AutomationRun(
            data: _data(posts: true),
            message: 'Done: 2 posts scheduled.',
          );
        },
      );
      await tester.tap(find.text('Run now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Run automation now?'), findsOneWidget);
      expect(ran, isEmpty);
      await tester.tap(find.text('Run now').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ran, [null]);
      expect(find.text('Done: 2 posts scheduled.'), findsOneWidget);
    });

    testWidgets('Not now does not run it', (tester) async {
      var ran = false;
      await open(
        tester,
        data: _data(replies: true),
        runNow: (loc) async {
          ran = true;
          return AutomationRun(data: _data(), message: '');
        },
      );
      await tester.tap(find.text('Run now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Not now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ran, isFalse);
    });

    testWidgets('the server saying no is shown as it is', (tester) async {
      await open(
        tester,
        data: _data(posts: true),
        runNow: (loc) async => throw StateError('offline'),
      );
      await tester.tap(find.text('Run now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Run now').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('no Run now when nothing can run', (tester) async {
      await open(tester, data: _data(qr: true));
      expect(find.text('Run now'), findsNothing);
      await open(tester, data: _data(posts: true, hasLocation: false));
      expect(find.text('Run now'), findsNothing);
    });

    testWidgets('posts are chosen per week and saved that way', (tester) async {
      final saved = <Map<String, dynamic>>[];
      await open(
        tester,
        data: _data(perWeek: 3),
        save: (body, loc) async {
          saved.add(body);
          return _data(perWeek: 3);
        },
      );
      expect(find.text('Make 3 posts a week'), findsOneWidget);
      expect(find.textContaining('Post one every'), findsNothing);
      final slider = find.byType(Slider).first;
      await tester.drag(slider, const Offset(60, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single.keys.single, 'posts_per_week');
    });

    testWidgets('a tone of your own can be written and saved', (tester) async {
      final saved = <Map<String, dynamic>>[];
      await open(
        tester,
        data: _data(),
        save: (body, loc) async {
          saved.add(body);
          return _data();
        },
      );
      await tester.ensureVisible(find.text('Write your own'));
      await tester.tap(find.text('Write your own'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'cheerful and brief',
      );
      await tester.tap(find.text('Use this tone'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved, [
        {'reply_tone': 'cheerful and brief'},
      ]);
    });

    testWidgets('each location has its own settings', (tester) async {
      final asked = <String?>[];
      await open(
        tester,
        data: _data(),
        load: (loc) async {
          asked.add(loc);
          return _data();
        },
      );
      expect(asked, [null]);
      LocationStore.selectedId.value = 'loc-2';
      await _settle(tester);
      expect(asked, [null, 'loc-2']);
    });
  });

  group('the brand kit', () {
    Future<List<Map<String, String>>> openCard(
      WidgetTester tester, {
      AutomationBrand brand = const AutomationBrand(),
      Future<PickedLogo?> Function()? pickLogo,
      Future<({String url, String path})> Function(PickedLogo)? uploadLogo,
      bool ok = true,
      double scale = 1,
      Size size = const Size(420, 2200),
    }) async {
      await _view(tester, size: size);
      final saved = <Map<String, String>>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: c!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BrandKitCard(
                brand: brand,
                onSave: (f) async {
                  saved.add(f);
                  return ok;
                },
                pickLogo: pickLogo,
                uploadLogo: uploadLogo,
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      return saved;
    }

    testWidgets('saves the details and the chosen colours', (tester) async {
      final saved = await openCard(tester);
      final fields = find.byType(TextField);
      // colour code 1, colour code 2, tagline, phone, website, email
      await tester.enterText(fields.at(0), '#112233');
      await tester.enterText(fields.at(2), 'Fresh daily');
      await tester.enterText(fields.at(3), '+91 98765 43210');
      await tester.enterText(fields.at(4), 'shop.in');
      await tester.enterText(fields.at(5), 'hi@shop.in');
      await tester.ensureVisible(find.text('Save brand kit'));
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single, {
        'primary_color': '#112233',
        'tagline': 'Fresh daily',
        'phone': '+91 98765 43210',
        'website': 'shop.in',
        'email': 'hi@shop.in',
      });
      expect(find.text('Brand kit saved.'), findsOneWidget);
    });

    testWidgets('tapping a colour dot chooses it', (tester) async {
      final saved = await openCard(tester);
      await tester.tap(find.bySemanticsLabel('Main colour #0A7D47'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save brand kit'));
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single['primary_color'], '#0A7D47');
    });

    testWidgets('a wrong colour or email stops the save and says why', (
      tester,
    ) async {
      final saved = await openCard(tester);
      await tester.enterText(find.byType(TextField).at(0), '#12');
      await tester.ensureVisible(find.text('Save brand kit'));
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();
      expect(saved, isEmpty);
      expect(find.textContaining('main colour'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '');
      await tester.enterText(find.byType(TextField).at(5), 'oops');
      await tester.tap(find.text('Save brand kit'));
      await tester.pump();
      expect(saved, isEmpty);
      expect(find.textContaining('email'), findsWidgets);
    });

    testWidgets('the saved details are shown when it opens', (tester) async {
      await openCard(
        tester,
        brand: const AutomationBrand(
          tagline: 'Fresh daily',
          email: 'hi@shop.in',
          primaryColor: '#112233',
        ),
      );
      expect(find.text('Fresh daily'), findsOneWidget);
      expect(find.text('hi@shop.in'), findsOneWidget);
      expect(find.text('#112233'), findsOneWidget);
      expect(find.text('Upload logo'), findsOneWidget);
    });

    testWidgets('a new logo is uploaded and saved on its own', (tester) async {
      final saved = await openCard(
        tester,
        pickLogo: () async =>
            PickedLogo(Uint8List.fromList([1, 2, 3]), 'logo.png'),
        uploadLogo: (l) async => (url: 'https://x/l.png', path: 'gbp/l.png'),
      );
      await tester.tap(find.text('Upload logo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved.single, {
        'logo_url': 'https://x/l.png',
        'logo_path': 'gbp/l.png',
      });
      expect(find.text('Logo saved.'), findsOneWidget);
    });

    testWidgets('choosing no photo changes nothing', (tester) async {
      final saved = await openCard(tester, pickLogo: () async => null);
      await tester.tap(find.text('Upload logo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved, isEmpty);
    });

    testWidgets('a failed upload says why and saves nothing', (tester) async {
      final saved = await openCard(
        tester,
        pickLogo: () async => PickedLogo(Uint8List.fromList([1]), 'logo.png'),
        uploadLogo: (l) async => throw StateError('too big'),
      );
      await tester.tap(find.text('Upload logo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(saved, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await openCard(tester, scale: 1.5, size: const Size(320, 3200));
      expectNoRealErrors(tester);
    });
  });
}
