import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/widgets/login/code_pills.dart';
import 'package:review_flow/widgets/login/drawn_check.dart';
import 'package:review_flow/widgets/login/login_palette.dart';
import 'package:review_flow/widgets/login/ring_badge.dart';
import 'package:review_flow/widgets/login/round_arrow_button.dart';
import 'package:review_flow/widgets/login/soft_segmented.dart';
import 'package:review_flow/widgets/login/soft_surface.dart';
import 'package:review_flow/widgets/login/step_dots.dart';
import 'package:review_flow/widgets/login/theme_toggle.dart';

import 'test_helpers.dart';

Widget _host(
  Widget child, {
  LoginPalette palette = LoginPalette.light,
  double textScale = 1,
  bool reduceMotion = false,
}) => MaterialApp(
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduceMotion,
    ),
    child: c!,
  ),
  home: LoginTheme(
    palette: palette,
    child: Scaffold(
      backgroundColor: palette.background,
      body: Center(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  ),
);

/// The turning ring of the busy button.
final _ring = find.descendant(
  of: find.byType(RoundArrowButton),
  matching: find.byType(RotationTransition),
);

Future<void> _small(WidgetTester tester) async {
  ignoreFontErrors();
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('palette', () {
    test('light and dark both have readable text', () {
      double ratio(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
        return (hi + 0.05) / (lo + 0.05);
      }

      for (final p in [LoginPalette.light, LoginPalette.dark]) {
        expect(ratio(p.text, p.card), greaterThan(7));
        expect(ratio(p.textMuted, p.card), greaterThan(4.5));
        expect(ratio(p.onAccentDeep, p.accentDeep), greaterThan(4.5));
        expect(ratio(p.error, p.card), greaterThan(4.5));
        // The gold is a graphic (arc, check): 3:1.
        expect(ratio(p.accent, p.card), greaterThan(3));
      }
    });

    testWidgets('no LoginTheme above means the light palette', (tester) async {
      late LoginPalette seen;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            seen = LoginTheme.of(context);
            return const SizedBox();
          },
        ),
      );
      expect(identical(seen, LoginPalette.light), isTrue);
    });
  });

  group('SoftSegmented', () {
    testWidgets('shows the labels and reports the one tapped', (tester) async {
      ignoreFontErrors();
      var selected = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _host(
            SoftSegmented(
              labels: const ['Sign in', 'Join'],
              selected: selected,
              onChanged: (i) => setState(() => selected = i),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Join'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(selected, 1);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Join')),
        matchesSemantics(
          label: 'Join',
          isButton: true,
          isSelected: true,
          isEnabled: true,
          hasEnabledState: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('switched off ignores taps', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(
        _host(
          const SoftSegmented(
            labels: ['Sign in', 'Join'],
            selected: 0,
            onChanged: null,
          ),
        ),
      );
      await tester.tap(find.text('Join'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Sign in'), findsOneWidget);
    });
  });

  group('RoundArrowButton', () {
    testWidgets('calls onPressed, and a screen reader can find it', (
      tester,
    ) async {
      ignoreFontErrors();
      var taps = 0;
      await tester.pumpWidget(
        _host(RoundArrowButton(onPressed: () => taps++, label: 'Continue')),
      );
      await tester.tap(find.byType(RoundArrowButton));
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 1);
      expect(find.bySemanticsLabel('Continue'), findsOneWidget);
    });

    testWidgets('busy turns a ring and does not take taps', (tester) async {
      ignoreFontErrors();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          RoundArrowButton(
            onPressed: () => taps++,
            label: 'Continue',
            busy: true,
          ),
        ),
      );
      await tester.tap(find.byType(RoundArrowButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 0);
      expect(_ring, findsOneWidget);
      // Not busy any more: the ring stops and the button works again.
      await tester.pumpWidget(
        _host(RoundArrowButton(onPressed: () => taps++, label: 'Continue')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_ring, findsNothing);
      await tester.tap(find.byType(RoundArrowButton));
      expect(taps, 1);
    });

    testWidgets('onPressed null is off', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(
        _host(const RoundArrowButton(onPressed: null, label: 'Continue')),
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Continue'))
            .flagsCollection
            .isEnabled
            .toString(),
        isNot('Tristate.isTrue'),
      );
    });

    testWidgets('reduced motion: the busy ring does not turn', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(
        _host(
          const RoundArrowButton(
            onPressed: null,
            label: 'Continue',
            busy: true,
          ),
          reduceMotion: true,
        ),
      );
      // Nothing keeps scheduling frames, so this settles.
      await tester.pumpAndSettle();
    });
  });

  group('RingBadge and DrawnCheck', () {
    testWidgets('idle shows the icon, success the check and a label', (
      tester,
    ) async {
      ignoreFontErrors();
      await tester.pumpWidget(_host(const RingBadge(progress: 0.4)));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byIcon(Icons.fingerprint_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Signed in'), findsNothing);

      await tester.pumpWidget(
        _host(const RingBadge(progress: 1, success: true)),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byType(DrawnCheck), findsOneWidget);
      expect(find.bySemanticsLabel('Signed in'), findsOneWidget);
    });

    testWidgets('reduced motion shows the finished check at once', (
      tester,
    ) async {
      ignoreFontErrors();
      await tester.pumpWidget(
        _host(DrawnCheck(color: LoginPalette.light.accent), reduceMotion: true),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DrawnCheck), findsOneWidget);
    });
  });

  group('CodePills', () {
    testWidgets('shows each digit of the code', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(_host(const CodePills(value: '482961')));
      await tester.pump(const Duration(milliseconds: 400));
      for (final d in ['4', '8', '2', '9', '6', '1']) {
        expect(find.text(d), findsOneWidget);
      }
      expect(find.text('–'), findsOneWidget);
    });

    testWidgets('a wrong code turns the dash into a "!"', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(_host(const CodePills(value: '482961')));
      await tester.pumpWidget(
        _host(const CodePills(value: '482961', state: CodePillsState.error)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('!'), findsOneWidget);
      expect(find.text('–'), findsNothing);
    });

    testWidgets('a right code lets the pills fade away', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(
        _host(const CodePills(value: '482961', state: CodePillsState.success)),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final o = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
      expect(o.opacity, 0);
    });

    testWidgets('an empty code shows two empty pills and no digits', (
      tester,
    ) async {
      ignoreFontErrors();
      await tester.pumpWidget(_host(const CodePills(value: '')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Text), findsOneWidget); // only the dash
    });

    testWidgets('fits a 320 px phone at 1.5x text', (tester) async {
      await _small(tester);
      await tester.pumpWidget(
        _host(const CodePills(value: '482961'), textScale: 1.5),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expectNoRealErrors(tester);
    });
  });

  group('the small pieces', () {
    testWidgets('StepDots says which step it is', (tester) async {
      ignoreFontErrors();
      await tester.pumpWidget(_host(const StepDots(count: 3, index: 1)));
      expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
    });

    testWidgets('the theme toggle reports the new value', (tester) async {
      ignoreFontErrors();
      bool? seen;
      await tester.pumpWidget(
        _host(LoginThemeToggle(dark: false, onChanged: (v) => seen = v)),
      );
      await tester.tap(find.byType(LoginThemeToggle));
      expect(seen, isTrue);
      expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);
      await tester.pumpWidget(
        _host(LoginThemeToggle(dark: true, onChanged: (v) => seen = v)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);
      await tester.tap(find.byType(LoginThemeToggle));
      expect(seen, isFalse);
    });

    testWidgets('everything builds in the dark palette on a small phone', (
      tester,
    ) async {
      await _small(tester);
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LoginThemeToggle(dark: true, onChanged: (_) {}),
              const SoftSegmented(
                labels: ['Sign in', 'Join'],
                selected: 0,
                onChanged: null,
              ),
              const SizedBox(height: 12),
              const RingBadge(progress: 0.5, size: 88),
              const StepDots(count: 3, index: 0),
              const CodePills(value: '48'),
              const SoftSurface(height: 40, child: Text('card')),
            ],
          ),
          palette: LoginPalette.dark,
          textScale: 1.5,
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      expectNoRealErrors(tester);
    });
  });
}
