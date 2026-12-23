import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/ai_media_models.dart';
import 'package:review_flow/services/api_service.dart';
import 'package:review_flow/widgets/ai_suggest_box.dart';

import 'test_helpers.dart';

void main() {
  group('the suggestion', () {
    test('caption and image idea are read and trimmed', () {
      final s = AiSuggestion.fromJson({
        'caption': '  Diwali offer: 20% off.  ',
        'image_prompt': ' A festive banner with diyas ',
      });
      expect(s.caption, 'Diwali offer: 20% off.');
      expect(s.imagePrompt, 'A festive banner with diyas');
      expect(s.isEmpty, isFalse);
    });

    test('nothing at all is empty', () {
      expect(AiSuggestion.fromJson({}).isEmpty, isTrue);
      expect(AiSuggestion.fromJson({'caption': 'Hi'}).isEmpty, isFalse);
    });

    test('a long idea is cut to what the box takes', () {
      final long = 'a' * 1500;
      final s = AiSuggestion.fromJson({'image_prompt': long});
      expect(s.promptForBox.length, 1000);
      expect(
        AiSuggestion.fromJson({'image_prompt': 'short'}).promptForBox,
        'short',
      );
    });

    test('the goals are the ones the server knows', () {
      final keys = kAiThemes.map((t) => t.key).toList();
      expect(keys.first, '');
      expect(keys, containsAll(['PROMO', 'NEW', 'SEASONAL', 'TESTIMONIAL']));
      expect(keys, containsAll(['SERVICE', 'TIP', 'ANNOUNCEMENT', 'EVENT']));
      expect(keys.toSet().length, keys.length);
    });
  });

  group('service', () {
    final source = File(
      'lib/services/ai_media_service.dart',
    ).readAsStringSync();

    test('suggest, list and generate are scoped to a location', () {
      expect(source, contains("'/ai-media/suggest\${_scope(locationId)}'"));
      expect(source, contains("'/ai-media\${_scope(locationId)}'"));
      expect(source, contains("'?location=\$locationId'"));
    });

    test('the goal is sent only when one is chosen', () {
      expect(
        source,
        contains("if (theme != null && theme.isNotEmpty) 'theme': theme"),
      );
    });
  });

  group('AiSuggestBox', () {
    Future<TextEditingController> pump(
      WidgetTester tester, {
      required Future<AiSuggestion> Function(String theme) suggest,
      String typed = '',
      double textScale = 1,
      Size size = const Size(420, 1200),
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prompt = TextEditingController(text: typed);
      addTearDown(prompt.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AiSuggestBox(prompt: prompt, suggest: suggest),
            ),
          ),
        ),
      );
      return prompt;
    }

    const idea = AiSuggestion(
      caption: 'Festive offer: 20% off all sweets this week.',
      imagePrompt: 'A festive Diwali banner with diyas and gold text',
    );

    testWidgets('fills the description box and shows the caption', (
      tester,
    ) async {
      final asked = <String>[];
      final prompt = await pump(
        tester,
        suggest: (theme) async {
          asked.add(theme);
          return idea;
        },
      );

      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(asked, ['']);
      expect(prompt.text, 'A festive Diwali banner with diyas and gold text');
      expect(find.text('Suggested caption'), findsOneWidget);
      expect(
        find.text('Festive offer: 20% off all sweets this week.'),
        findsOneWidget,
      );
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
    });

    testWidgets('the chosen goal is sent', (tester) async {
      final asked = <String>[];
      await pump(
        tester,
        suggest: (theme) async {
          asked.add(theme);
          return idea;
        },
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Promotion / Offer').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(asked, ['PROMO']);
    });

    testWidgets('asks before replacing what was typed', (tester) async {
      var calls = 0;
      final prompt = await pump(
        tester,
        typed: 'My own idea',
        suggest: (theme) async {
          calls++;
          return idea;
        },
      );

      await tester.tap(find.text('Suggest for my business'));
      await tester.pumpAndSettle();
      expect(find.text('Replace what you wrote?'), findsOneWidget);

      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(prompt.text, 'My own idea');

      await tester.tap(find.text('Suggest for my business'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 1);
      expect(prompt.text, startsWith('A festive Diwali banner'));
    });

    testWidgets('a refusal from the server is shown, the box is left alone', (
      tester,
    ) async {
      final prompt = await pump(
        tester,
        typed: '',
        suggest: (theme) async => throw ApiException(
          'Connect your Google Business Profile first so suggestions match your business.',
          statusCode: 422,
        ),
      );

      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.textContaining('Connect your Google Business Profile'),
        findsOneWidget,
      );
      expect(prompt.text, '');
      expect(find.text('Suggested caption'), findsNothing);
    });

    testWidgets('an empty answer says so', (tester) async {
      await pump(
        tester,
        suggest: (theme) async =>
            const AiSuggestion(caption: '', imagePrompt: ''),
      );
      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('no idea this time'), findsOneWidget);
    });

    testWidgets('the button waits while it thinks', (tester) async {
      final pending = Completer<AiSuggestion>();
      await pump(tester, suggest: (theme) => pending.future);
      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      expect(find.text('Thinking...'), findsOneWidget);
      pending.complete(idea);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Suggest for my business'), findsOneWidget);
    });

    testWidgets('copy says it was copied', (tester) async {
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
      await pump(tester, suggest: (theme) async => idea);
      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.ensureVisible(find.text('Copy'));
      await tester.tap(find.text('Copy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Caption copied.'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await pump(
        tester,
        suggest: (theme) async => idea,
        textScale: 1.5,
        size: const Size(360, 640),
      );
      await tester.tap(find.text('Suggest for my business'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expectNoRealErrors(tester);
    });
  });
}
