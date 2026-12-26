import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:review_flow/screens/login_screen.dart';
import 'package:review_flow/widgets/login/login_palette.dart';
import 'package:review_flow/widgets/login/login_theme_store.dart';
import 'package:review_flow/widgets/login/ring_badge.dart';
import 'package:review_flow/widgets/login/round_arrow_button.dart';
import 'package:review_flow/widgets/login/theme_toggle.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const _secure = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Future<void> _open(
  WidgetTester tester, {
  required VoidCallback onLoggedIn,
  bool reduceMotion = false,
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: c!,
      ),
      home: LoginScreen(onLoggedIn: onLoggedIn),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

LoginPalette _palette(WidgetTester tester) =>
    LoginTheme.of(tester.element(find.byType(LoginThemeToggle)));

void main() {
  setUp(() {
    LoginThemeStore.lastKnown = null;
    SharedPreferences.setMockInitialValues({});
  });

  group('light and dark', () {
    testWidgets('starts light and the switch makes it dark, and is saved', (
      tester,
    ) async {
      await _open(tester, onLoggedIn: () {});
      expect(_palette(tester).isDark, isFalse);

      await tester.tap(find.byType(LoginThemeToggle));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_palette(tester).isDark, isTrue);
      expect(find.text('Welcome back'), findsOneWidget);
      expectNoRealErrors(tester);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(LoginThemeStore.key), isTrue);

      await tester.tap(find.byType(LoginThemeToggle));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_palette(tester).isDark, isFalse);
      expect(prefs.getBool(LoginThemeStore.key), isFalse);
    });

    testWidgets('a saved dark choice is there the next time', (tester) async {
      SharedPreferences.setMockInitialValues({LoginThemeStore.key: true});
      await _open(tester, onLoggedIn: () {});
      expect(_palette(tester).isDark, isTrue);
    });

    testWidgets('a page opened again in the same run starts in that look', (
      tester,
    ) async {
      // Signing out shows the login page again: no flash of the other look.
      LoginThemeStore.lastKnown = true;
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoggedIn: () {})),
      );
      // First frame, before anything was read from the phone.
      expect(_palette(tester).isDark, isTrue);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a choice made at once is not undone by the saved one', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({LoginThemeStore.key: true});
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoggedIn: () {})),
      );
      // Tap before the saved value has been read: dark -> the tap wins.
      await tester.tap(find.byType(LoginThemeToggle));
      await tester.pump(const Duration(seconds: 1));
      expect(_palette(tester).isDark, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(LoginThemeStore.key), isTrue);
    });

    testWidgets('dark: the code step, an error and the email form all fit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({LoginThemeStore.key: true});
      await _open(tester, onLoggedIn: () {});
      await tester.tap(find.text('Send code'));
      await tester.pump();
      expect(find.textContaining('Enter your 10-digit'), findsOneWidget);
      await tester.ensureVisible(find.text('Use email and password instead'));
      await tester.tap(find.text('Use email and password instead'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byType(RoundArrowButton));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Enter your email address.'), findsOneWidget);
      expectNoRealErrors(tester);
    });
  });

  group('signed in', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secure, (call) async => null);
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secure, null);
    });

    Future<void> signIn(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Use email and password instead'));
      await tester.tap(find.text('Use email and password instead'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'asha@example.com');
      await tester.tap(find.byType(RoundArrowButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.enterText(find.byType(TextField), 'Secret123');
      await tester.tap(find.byType(RoundArrowButton));
      // The request answers; the page then shows the success state.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    final ok = MockClient(
      (r) async => http.Response(
        jsonEncode({
          'success': true,
          'data': {'token': 'abc'},
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );

    testWidgets("shows \"You're in\", and moves on about a second later", (
      tester,
    ) async {
      var moved = 0;
      await http.runWithClient(() async {
        await _open(tester, onLoggedIn: () => moved++);
        await signIn(tester);

        // The words swap with a short fade.
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text("You're in"), findsOneWidget);
        expect(find.text('Signed in securely'), findsOneWidget);
        expect(find.text('Welcome back'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(find.bySemanticsLabel('Signed in'), findsOneWidget);
        expect(tester.widget<RingBadge>(find.byType(RingBadge)).success, true);
        expect(moved, 0);

        await tester.pump(const Duration(milliseconds: 300));
        expect(moved, 0);
        await tester.pump(const Duration(milliseconds: 500));
        expect(moved, 1);
        expectNoRealErrors(tester);
      }, () => ok);
    });

    testWidgets('reduced motion waits a shorter moment', (tester) async {
      var moved = 0;
      await http.runWithClient(() async {
        await _open(tester, onLoggedIn: () => moved++, reduceMotion: true);
        await signIn(tester);
        expect(find.text("You're in"), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 400));
        expect(moved, 1);
      }, () => ok);
    });

    testWidgets('a refused sign-in shows no success and does not move on', (
      tester,
    ) async {
      var moved = 0;
      final refuse = MockClient(
        (r) async => http.Response(
          jsonEncode({'success': false, 'message': 'Wrong password.'}),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await http.runWithClient(() async {
        await _open(tester, onLoggedIn: () => moved++);
        await signIn(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text("You're in"), findsNothing);
        expect(find.text('Wrong password.'), findsOneWidget);
        expect(moved, 0);
      }, () => refuse);
    });

    testWidgets('the app still moves on if the page is gone in that second', (
      tester,
    ) async {
      var moved = 0;
      await http.runWithClient(() async {
        await _open(tester, onLoggedIn: () => moved++);
        await signIn(tester);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        expect(moved, 1);
      }, () => ok);
    });

    testWidgets('iOS: the same, no Google on the page', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        var moved = 0;
        await http.runWithClient(() async {
          await _open(tester, onLoggedIn: () => moved++);
          expect(find.text('Continue with Google'), findsNothing);
          await signIn(tester);
          await tester.pump(const Duration(seconds: 2));
          expect(moved, 1);
        }, () => ok);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
