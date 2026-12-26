import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:review_flow/screens/login_screen.dart';
import 'package:review_flow/widgets/login/round_arrow_button.dart';
import 'package:review_flow/widgets/login/soft_segmented.dart';
import 'package:review_flow/widgets/login/step_dots.dart';
import 'package:review_flow/widgets/otp_sign_in_form.dart';
import 'package:review_flow/widgets/password_rules.dart';

import 'test_helpers.dart';

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(420, 1600),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: c!,
      ),
      home: LoginScreen(onLoggedIn: () {}),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _emailMode(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Use email and password instead'));
  await tester.tap(find.text('Use email and password instead'));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _go(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(RoundArrowButton));
  await tester.tap(find.byType(RoundArrowButton));
  await _slide(tester);
}

/// Lets a step slide finish: one frame to start it, its 300 ms, and one more
/// frame in which the old field is taken away.
Future<void> _slide(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

void main() {
  group('the card', () {
    testWidgets('has the Sign in | Join pill, the ring and the mobile form', (
      tester,
    ) async {
      await _open(tester);
      expect(find.byType(SoftSegmented), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Create account'), findsNothing);
      expect(find.byType(OtpSignInForm), findsOneWidget);
      // The mobile number form has its own round button: Send code.
      expect(find.text('Send code'), findsOneWidget);
      expectNoRealErrors(tester);
    });
  });

  group('email sign in, one field at a time', () {
    testWidgets('an empty or wrong email stops at the first step', (
      tester,
    ) async {
      await _open(tester);
      await _emailMode(tester);
      await _go(tester);
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Password'), findsNothing);

      await _type(tester, 'asha');
      // Typing clears the message.
      expect(find.text('Enter your email address.'), findsNothing);
      await _go(tester);
      expect(
        find.text('Enter a valid email, like name@example.com.'),
        findsOneWidget,
      );
      expect(find.text('Password'), findsNothing);
      expectNoRealErrors(tester);
    });

    testWidgets('a good email moves on, Back keeps what was typed', (
      tester,
    ) async {
      await _open(tester);
      await _emailMode(tester);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await _slide(tester);
      expect(find.text('Email address'), findsOneWidget);
      expect(find.text('asha@example.com'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
    });

    testWidgets('the keyboard Next / Done key moves on too', (tester) async {
      await _open(tester);
      await _emailMode(tester);
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'asha@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Password'), findsOneWidget);
    });

    testWidgets('the eye shows and hides the password', (tester) async {
      await _open(tester);
      await _emailMode(tester);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        true,
      );
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        false,
      );
    });

    testWidgets('the dots and the button label follow the step', (
      tester,
    ) async {
      await _open(tester);
      await _emailMode(tester);
      expect(find.bySemanticsLabel('Step 1 of 2'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      expect(find.bySemanticsLabel('Step 2 of 2'), findsOneWidget);
      // On the last step the button says what it will do.
      expect(find.text('Sign in'), findsNWidgets(2)); // pill + button
    });

    testWidgets('the last step sends the same request as before', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final client = MockClient((r) async {
        requests.add(r);
        return http.Response(
          jsonEncode({'success': false, 'message': 'Wrong password.'}),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await http.runWithClient(() async {
        await _open(tester);
        await _emailMode(tester);
        await _type(tester, ' asha@example.com ');
        await _go(tester);
        await _type(tester, 'Secret123');
        await _go(tester);
        await tester.pump(const Duration(milliseconds: 300));
      }, () => client);
      expect(requests, hasLength(1));
      expect(requests.single.url.path, endsWith('/auth/login'));
      expect(jsonDecode(requests.single.body), {
        'email': 'asha@example.com',
        'password': 'Secret123',
      });
      expect(find.text('Wrong password.'), findsOneWidget);
      expectNoRealErrors(tester);
    });

    testWidgets('no password: the message shows and nothing is sent', (
      tester,
    ) async {
      var sent = 0;
      final client = MockClient((r) async {
        sent++;
        return http.Response('{}', 500);
      });
      await http.runWithClient(() async {
        await _open(tester);
        await _emailMode(tester);
        await _type(tester, 'asha@example.com');
        await _go(tester);
        await _go(tester);
      }, () => client);
      expect(sent, 0);
      expect(find.text('Enter your password.'), findsOneWidget);
    });
  });

  group('Join with email', () {
    Future<void> toPassword(WidgetTester tester) async {
      await tester.tap(find.text('Join'));
      await tester.pump(const Duration(milliseconds: 400));
      await _emailMode(tester);
      expect(find.text('Business name'), findsOneWidget);
      await _type(tester, 'Shine Salon');
      await _go(tester);
      expect(find.text('Full name'), findsOneWidget);
      await _type(tester, 'Asha Rao');
      await _go(tester);
      expect(find.text('Email address'), findsOneWidget);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      expect(find.text('Password'), findsOneWidget);
    }

    testWidgets('four steps, and the password rule is shown', (tester) async {
      await _open(tester);
      await toPassword(tester);
      expect(find.bySemanticsLabel('Step 4 of 4'), findsOneWidget);
      expect(find.byType(PasswordRulesView), findsOneWidget);
      expect(find.text('Forgot password?'), findsNothing);
      expect(find.text('Create account'), findsWidgets);
      expectNoRealErrors(tester);
    });

    testWidgets('a weak password is refused before anything is sent', (
      tester,
    ) async {
      var sent = 0;
      final client = MockClient((r) async {
        sent++;
        return http.Response('{}', 500);
      });
      await http.runWithClient(() async {
        await _open(tester);
        await toPassword(tester);
        await _type(tester, 'short');
        await _go(tester);
      }, () => client);
      expect(sent, 0);
      expect(find.textContaining('Use at least 8 characters'), findsOneWidget);
    });

    testWidgets('a good password sends the same sign-up request as before', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final client = MockClient((r) async {
        requests.add(r);
        return http.Response(
          jsonEncode({'success': false, 'message': 'Email already used.'}),
          422,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await http.runWithClient(() async {
        await _open(tester);
        await toPassword(tester);
        await _type(tester, 'Secret123');
        await _go(tester);
        await tester.pump(const Duration(milliseconds: 300));
      }, () => client);
      expect(requests.single.url.path, endsWith('/auth/register'));
      expect(jsonDecode(requests.single.body), {
        'company_name': 'Shine Salon',
        'name': 'Asha Rao',
        'email': 'asha@example.com',
        'password': 'Secret123',
        'password_confirmation': 'Secret123',
      });
    });

    testWidgets('switching Sign in / Join starts again at the first field', (
      tester,
    ) async {
      await _open(tester);
      await toPassword(tester);
      await tester.tap(find.text('Sign in').first);
      await _slide(tester);
      expect(find.text('Email address'), findsOneWidget);
      expect(find.byType(StepDots), findsOneWidget);
      expect(find.bySemanticsLabel('Step 1 of 2'), findsOneWidget);
    });
  });

  group('every phone', () {
    testWidgets('a small phone with big text fits, in both modes', (
      tester,
    ) async {
      await _open(tester, size: const Size(320, 640), textScale: 1.5);
      expectNoRealErrors(tester);
      await _emailMode(tester);
      expectNoRealErrors(tester);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      expectNoRealErrors(tester);
      await tester.ensureVisible(find.text('Join'));
      await tester.tap(find.text('Join'));
      await tester.pump(const Duration(milliseconds: 500));
      expectNoRealErrors(tester);
    });

    testWidgets('reduced motion: nothing keeps animating', (tester) async {
      await _open(tester, reduceMotion: true);
      await _emailMode(tester);
      await _type(tester, 'asha@example.com');
      await _go(tester);
      await tester.pumpAndSettle();
      expect(find.text('Password'), findsOneWidget);
    });

    testWidgets('iOS: no Google, the plan note shows on the sign-up password', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await _open(tester);
        expect(find.text('Continue with Google'), findsNothing);
        await tester.tap(find.text('Join'));
        await tester.pump(const Duration(milliseconds: 400));
        await _emailMode(tester);
        await _type(tester, 'Shine Salon');
        await _go(tester);
        await _type(tester, 'Asha Rao');
        await _go(tester);
        await _type(tester, 'asha@example.com');
        await _go(tester);
        expect(
          find.textContaining('Eydia is a service for businesses'),
          findsOneWidget,
        );
        expectNoRealErrors(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
