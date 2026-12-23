import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_chatbot_screen.dart';
import 'package:review_flow/services/chatbot_media.dart';
import 'package:review_flow/widgets/rule_media_field.dart';

import 'test_helpers.dart';

WaChatRule _rule({
  String type = 'image',
  String text = '',
  String url = 'https://eydia.in/media/chatbot/2026/12/menu%20card.pdf',
}) => WaChatRule.fromJson({
  'id': 'r1',
  'keyword': 'menu',
  'match_type': 'contains',
  'response_type': type,
  'response_text': text,
  'media_url': url,
  'priority': 0,
  'is_active': true,
});

void main() {
  group('which files fit', () {
    test('media kinds', () {
      expect(isRuleMediaType('image'), isTrue);
      expect(isRuleMediaType('video'), isTrue);
      expect(isRuleMediaType('document'), isTrue);
      expect(isRuleMediaType('text'), isFalse);
      expect(isRuleMediaType('template'), isFalse);
    });

    test('a good file passes', () {
      expect(ruleMediaProblem('image', 'shop.jpg', 1000), isNull);
      expect(ruleMediaProblem('image', 'SHOP.PNG', 1000), isNull);
      expect(ruleMediaProblem('video', 'clip.mp4', 5 * 1024 * 1024), isNull);
      expect(ruleMediaProblem('video', 'clip.3gp', 1000), isNull);
      expect(ruleMediaProblem('document', 'menu.pdf', 1000), isNull);
      expect(ruleMediaProblem('document', 'rates.xlsx', 1000), isNull);
      expect(ruleMediaProblem('document', 'a.pdf', kRuleMediaMaxBytes), isNull);
    });

    test('too big, empty, or the wrong kind says why', () {
      expect(
        ruleMediaProblem('video', 'clip.mp4', kRuleMediaMaxBytes + 1),
        'That video is over 16 MB. Choose a smaller one.',
      );
      expect(
        ruleMediaProblem('image', 'a.jpg', 0),
        'That file is empty. Choose another photo.',
      );
      expect(
        ruleMediaProblem('image', 'a.pdf', 10),
        'WhatsApp can send these as a photo: JPG, JPEG, PNG, WEBP.',
      );
      expect(ruleMediaProblem('document', 'noending', 10), isNotNull);
      expect(ruleMediaProblem('video', 'a.mov', 10), isNotNull);
    });

    test('the picker is given only the endings that fit', () {
      expect(ruleMediaExtensions('document'), contains('pdf'));
      expect(ruleMediaExtensions('document'), isNot(contains('mp4')));
      expect(ruleMediaExtensions('text'), isEmpty);
    });
  });

  group('photo names from the phone', () {
    test('a name the server takes is kept', () {
      expect(ruleImageFileName('shop.jpg'), 'shop.jpg');
      expect(ruleImageFileName('Shop.PNG'), 'Shop.PNG');
      expect(ruleImageFileName('a.webp'), 'a.webp');
    });

    test('an iPhone .heic name becomes .jpg (the picker re-encodes it)', () {
      expect(ruleImageFileName('IMG_1234.HEIC'), 'IMG_1234.jpg');
      expect(ruleImageFileName('photo.heif'), 'photo.jpg');
    });

    test('no ending, or no name at all', () {
      expect(ruleImageFileName('photo'), 'photo.jpg');
      expect(ruleImageFileName(''), 'photo.jpg');
      expect(ruleImageFileName('   '), 'photo.jpg');
    });
  });

  test('the name shown comes from the address', () {
    expect(
      ruleMediaNameFromUrl(
        'https://eydia.in/media/chatbot/2026/12/menu%20card.pdf',
      ),
      'menu card.pdf',
    );
    expect(ruleMediaNameFromUrl('https://eydia.in/'), 'File');
    expect(ruleMediaNameFromUrl(''), 'File');
  });

  group('the rule', () {
    test('media_url is read', () {
      expect(_rule().mediaUrl, contains('menu%20card.pdf'));
      expect(WaChatRule.fromJson({'id': 'x', 'keyword': 'k'}).mediaUrl, '');
    });

    test('what it sends, as one line', () {
      expect(
        ruleReplyLine(_rule(type: 'document')),
        'Sends a document: menu card.pdf',
      );
      expect(
        ruleReplyLine(_rule(type: 'image', text: 'Our menu')),
        'Sends a photo: menu card.pdf, caption "Our menu"',
      );
      expect(ruleReplyLine(_rule(type: 'video', url: '')), 'Sends a video');
      expect(
        ruleReplyLine(
          WaChatRule.fromJson({
            'id': 'x',
            'keyword': 'k',
            'response_type': 'text',
            'response_text': 'Hi',
          }),
        ),
        'Replies: Hi',
      );
    });
  });

  group('service', () {
    final source = File(
      'lib/services/whatsapp_service.dart',
    ).readAsStringSync();

    test('uploads go to the chatbot media route, as a file', () {
      expect(source, contains("'/chatbots/upload-media'"));
      expect(source, contains("field: 'file'"));
    });

    test('the rule carries media_url when saved', () {
      expect(source, contains("'media_url': ?mediaUrl"));
    });
  });

  group('RuleMediaField', () {
    Future<void> pump(
      WidgetTester tester, {
      String type = 'image',
      String url = '',
      bool uploading = false,
      VoidCallback? onPick,
      VoidCallback? onClear,
      double width = 420,
    }) async {
      ignoreFontErrors();
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: RuleMediaField(
                responseType: type,
                url: url,
                uploading: uploading,
                onPick: onPick ?? () {},
                onClear: onClear ?? () {},
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('nothing chosen: a button and what is allowed', (tester) async {
      var picked = 0;
      await pump(tester, type: 'document', onPick: () => picked++);
      expect(find.text('Choose a document'), findsOneWidget);
      expect(find.textContaining('PDF, DOC'), findsOneWidget);
      expect(find.textContaining('16 MB'), findsOneWidget);
      await tester.tap(find.text('Choose a document'));
      expect(picked, 1);
    });

    testWidgets('a file chosen: its name, Change and Remove', (tester) async {
      var picked = 0;
      var cleared = 0;
      await pump(
        tester,
        type: 'document',
        url: 'https://eydia.in/media/a/menu%20card.pdf',
        onPick: () => picked++,
        onClear: () => cleared++,
      );
      expect(find.text('menu card.pdf'), findsOneWidget);
      expect(find.text('Sent as a document'), findsOneWidget);
      await tester.tap(find.text('Change'));
      await tester.tap(find.byTooltip('Remove the document'));
      expect(picked, 1);
      expect(cleared, 1);
    });

    testWidgets('uploading shows progress, no button', (tester) async {
      await pump(tester, type: 'video', uploading: true);
      expect(find.text('Uploading the video...'), findsOneWidget);
      expect(find.text('Choose a video'), findsNothing);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: RuleMediaField(
                responseType: 'document',
                url:
                    'https://eydia.in/media/a/a-very-long-file-name-for-the-menu-card.pdf',
                uploading: false,
                onPick: () {},
                onClear: () {},
              ),
            ),
          ),
        ),
      );
      expectNoRealErrors(tester);
    });
  });

  group('the rule editor', () {
    Future<void> open(WidgetTester tester, {WaChatRule? rule}) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RuleSheet(chatbotId: 'b1', rule: rule),
          ),
        ),
      );
    }

    testWidgets('a new rule replies with text, and offers five kinds', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Reply with'), findsOneWidget);
      expect(find.text('Reply'), findsOneWidget);
      expect(find.text('Choose a photo'), findsNothing);
    });

    testWidgets('Photo shows the file field and a caption, not the reply', (
      tester,
    ) async {
      await open(tester);
      // The match dropdown is first; the "Reply with" one is the second.
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photo').last);
      await tester.pumpAndSettle();

      expect(find.text('Choose a photo'), findsOneWidget);
      expect(find.text('Caption (optional)'), findsOneWidget);
      expect(find.text('Reply'), findsNothing);
    });

    testWidgets('saving a media rule with no file explains', (tester) async {
      await open(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Keyword'), 'menu');
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Document').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Add rule'));
      await tester.tap(find.text('Add rule'));
      await tester.pump();

      expect(find.text('Choose a document to send.'), findsOneWidget);
    });

    testWidgets('an existing photo rule shows its file', (tester) async {
      await open(
        tester,
        rule: _rule(
          type: 'document',
          url: 'https://eydia.in/media/a/menu%20card.pdf',
        ),
      );
      expect(find.text('menu card.pdf'), findsOneWidget);
      expect(find.text('Document'), findsWidgets);
    });
  });
}
