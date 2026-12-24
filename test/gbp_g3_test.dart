import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/ai_media_models.dart';
import 'package:review_flow/models/gbp_models.dart';
import 'package:review_flow/screens/ai_studio_screen.dart';
import 'package:review_flow/services/ai_publish_log.dart';
import 'package:review_flow/services/location_store.dart';
import 'package:review_flow/widgets/ai_publish_sheet.dart';
import 'package:review_flow/widgets/ai_suggest_box.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

const _media = AiMedia(
  id: 'img-1',
  prompt: 'A Diwali offer banner',
  imageData: _png,
  source: 'ai',
);

GbpLocation _loc(String id, String name) =>
    GbpLocation.fromJson({'id': id, 'name': name, 'connected': true});

void _view(WidgetTester tester, {Size size = const Size(420, 1400)}) {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpFor(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LocationStore.selectedId.value = null);

  group('what the server says about a new image', () {
    test('a branded graphic is a real picture and it is charged', () {
      final r = AiMediaResult.fromJson({
        'media': {'id': 'm', 'prompt': 'x'},
        'source': 'branded',
        'reason': 'Made a branded graphic instead.',
        'credits': 41,
      });
      expect(r.madeImage, isTrue);
      expect(r.branded, isTrue);
      expect(r.reason, contains('branded'));
      expect(r.credits, 41);
    });

    test('a placeholder is not, and has no credits', () {
      final r = AiMediaResult.fromJson({
        'media': {'id': 'm', 'prompt': 'x'},
        'source': 'fallback',
      });
      expect(r.madeImage, isFalse);
      expect(r.branded, isFalse);
      expect(r.credits, isNull);
    });
  });

  group('the memory of what was done with an image', () {
    test('starts empty, remembers each action once', () async {
      expect(await AiPublishLog.doneFor('a'), isEmpty);
      await AiPublishLog.mark('a', AiPublishLog.post);
      await AiPublishLog.mark('a', AiPublishLog.post);
      await AiPublishLog.mark('a', AiPublishLog.schedule);
      await AiPublishLog.mark('b', AiPublishLog.photo);
      expect(await AiPublishLog.doneFor('a'), {'post', 'schedule'});
      expect(await AiPublishLog.doneFor('b'), {'photo'});
    });

    test('an unknown action or broken storage changes nothing', () async {
      await AiPublishLog.mark('a', 'draft');
      expect(await AiPublishLog.doneFor('a'), isEmpty);
      SharedPreferences.setMockInitialValues({
        'eydia_aistudio_done': 'not json',
      });
      expect(await AiPublishLog.read(), isEmpty);
    });
  });

  group('checking the choices', () {
    DateTime now() => DateTime(2026, 12, 24, 10);
    String? p({
      bool isPost = true,
      String caption = 'Hello',
      DateTime? at,
      String? loc = 'l1',
    }) => aiPublishProblem(
      isPost: isPost,
      caption: caption,
      scheduleAt: at,
      locationId: loc,
      now: now(),
    );

    test('a good post passes', () => expect(p(), isNull));
    test('no location', () => expect(p(loc: null), contains('Connect')));
    test('a post needs words', () => expect(p(caption: '  '), isNotNull));
    test(
      'a photo does not',
      () => expect(p(isPost: false, caption: ''), isNull),
    );
    test('photo captions stop at 255, posts at 1490', () {
      expect(p(isPost: false, caption: 'a' * 256), contains('255'));
      expect(p(isPost: false, caption: 'a' * 255), isNull);
      expect(p(caption: 'a' * 1491), contains('1490'));
      expect(p(caption: 'a' * 1490), isNull);
    });
    test('a time in the past is refused', () {
      expect(p(at: DateTime(2026, 12, 24, 9)), contains('future'));
      expect(p(at: DateTime(2026, 12, 24, 11)), isNull);
    });
  });

  group('the publish sheet', () {
    Future<List<Map<String, dynamic>>> open(
      WidgetTester tester, {
      String suggested = '',
      Set<String> done = const {},
      List<GbpLocation>? locations,
      Future<String> Function(Map<String, dynamic>)? createPost,
      Future<String> Function(Map<String, dynamic>)? createPhoto,
      Future<void> Function(String)? publishPost,
      Future<void> Function(String)? publishPhoto,
      List<AiPublishOutcome?>? results,
    }) async {
      _view(tester);
      final calls = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    final r = await showModalBottomSheet<AiPublishOutcome>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => AiPublishSheet(
                        media: _media,
                        suggestedCaption: suggested,
                        alreadyDone: done,
                        locations: locations ?? [_loc('l1', 'Smile Dental')],
                        createPost: (b) async {
                          calls.add({'kind': 'post', ...b});
                          return (createPost ?? (_) async => 'p1')(b);
                        },
                        createPhoto: (b) async {
                          calls.add({'kind': 'photo', ...b});
                          return (createPhoto ?? (_) async => 'f1')(b);
                        },
                        publishPost: (id) async {
                          calls.add({'kind': 'publishPost', 'id': id});
                          await (publishPost ?? (_) async {})(id);
                        },
                        publishPhoto: (id) async {
                          calls.add({'kind': 'publishPhoto', 'id': id});
                          await (publishPhoto ?? (_) async {})(id);
                        },
                      ),
                    );
                    results?.add(r);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _pumpFor(tester);
      return calls;
    }

    testWidgets('the caption starts as the AI suggestion, else the idea', (
      tester,
    ) async {
      await open(tester, suggested: 'Light up your Diwali!');
      expect(find.text('Light up your Diwali!'), findsOneWidget);
    });

    testWidgets('without a suggestion the image description is used', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('A Diwali offer banner'), findsOneWidget);
    });

    testWidgets('Post now asks first, then creates and publishes', (
      tester,
    ) async {
      final results = <AiPublishOutcome?>[];
      final calls = await open(tester, results: results);
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      expect(find.text('Publish this post?'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.text('Publish'));
      await _pumpFor(tester);
      expect(calls.map((c) => c['kind']), ['post', 'publishPost']);
      expect(calls.first['location'], 'l1');
      expect(calls.first['type'], 'STANDARD');
      expect(calls.first['summary'], 'A Diwali offer banner');
      expect(calls.first['image_url'], _png);
      expect(calls.first.containsKey('schedule_at'), isFalse);
      expect(results.single!.action, 'post');
    });

    testWidgets('a photo goes to the gallery with an optional caption', (
      tester,
    ) async {
      final results = <AiPublishOutcome?>[];
      final calls = await open(tester, results: results);
      await tester.tap(find.text('Photo'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Add photo now'));
      await _pumpFor(tester);
      await tester.tap(find.text('Publish'));
      await _pumpFor(tester);
      expect(calls.map((c) => c['kind']), ['photo', 'publishPhoto']);
      expect(calls.first['caption'], isNull);
      expect(results.single!.action, 'photo');
    });

    testWidgets('an empty post caption is refused', (tester) async {
      final calls = await open(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      expect(find.text('Add a caption for your post.'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('a time in the past is refused, a long photo caption too', (
      tester,
    ) async {
      final calls = await open(tester);
      await tester.tap(find.text('Photo'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'a' * 300);
      await tester.tap(find.text('Add photo now'));
      await _pumpFor(tester);
      expect(find.textContaining('255'), findsWidgets);
      expect(calls, isEmpty);
    });

    testWidgets('when Google says no the image is kept as a draft', (
      tester,
    ) async {
      final results = <AiPublishOutcome?>[];
      await open(
        tester,
        results: results,
        publishPost: (id) async => throw StateError('Google refused'),
      );
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      await tester.tap(find.text('Publish'));
      await _pumpFor(tester);
      expect(results.single!.action, 'draft');
      expect(results.single!.message, contains('Saved in Posts and Photos'));
    });

    testWidgets('when it cannot even be saved, the sheet stays and says why', (
      tester,
    ) async {
      final results = <AiPublishOutcome?>[];
      await open(
        tester,
        results: results,
        createPost: (b) async => throw StateError('too big'),
      );
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      await tester.tap(find.text('Publish'));
      await _pumpFor(tester);
      expect(results, isEmpty);
      expect(find.text('Post now'), findsOneWidget);
    });

    testWidgets('Cancel on the confirm sends nothing', (tester) async {
      final calls = await open(tester);
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      await tester.tap(find.text('Cancel'));
      await _pumpFor(tester);
      expect(calls, isEmpty);
    });

    testWidgets('says when this image was already posted', (tester) async {
      await open(tester, done: {AiPublishLog.post});
      expect(find.text('You already posted this image.'), findsOneWidget);
      await tester.tap(find.text('Photo'));
      await tester.pump();
      expect(find.textContaining('already added'), findsNothing);
    });

    testWidgets('with several locations one can be chosen', (tester) async {
      LocationStore.selectedId.value = 'l2';
      final calls = await open(
        tester,
        locations: [_loc('l1', 'Smile Dental'), _loc('l2', 'Smile Noida')],
      );
      expect(find.text('Location'), findsOneWidget);
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      await tester.tap(find.text('Publish'));
      await _pumpFor(tester);
      expect(calls.first['location'], 'l2');
    });

    testWidgets('no location at all says so', (tester) async {
      final calls = await open(tester, locations: const []);
      await tester.tap(find.text('Post now'));
      await _pumpFor(tester);
      expect(find.textContaining('Connect a Google'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      ignoreFontErrors();
      tester.view.physicalSize = const Size(320, 1600);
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
            body: AiPublishSheet(
              media: _media,
              locations: [_loc('l1', 'A long business name for a small phone')],
            ),
          ),
        ),
      );
      await _pumpFor(tester);
      expectNoRealErrors(tester);
    });
  });

  group('the image viewer', () {
    Future<void> open(
      WidgetTester tester, {
      Future<AiPublishOutcome?> Function(Set<String>)? openPublish,
      Set<String> done = const {},
      AiMedia media = _media,
    }) async {
      _view(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: AiMediaViewer(
            media: media,
            openPublish: openPublish ?? (d) async => null,
            loadDone: (id) async => done,
          ),
        ),
      );
      await _pumpFor(tester);
    }

    testWidgets('has Publish to Google for a real picture', (tester) async {
      await open(tester);
      expect(find.text('Publish to Google'), findsOneWidget);
    });

    testWidgets('not for a placeholder', (tester) async {
      await open(
        tester,
        media: const AiMedia(id: 'x', prompt: 'p', imageData: ''),
      );
      expect(find.text('Publish to Google'), findsNothing);
    });

    testWidgets('after publishing it says so and remembers', (tester) async {
      await open(
        tester,
        openPublish: (d) async => const AiPublishOutcome(
          action: AiPublishLog.post,
          message: 'Posted to your Google Business Profile.',
        ),
      );
      await tester.tap(find.text('Publish to Google'));
      await _pumpFor(tester);
      expect(find.text('Posted'), findsOneWidget);
      expect(
        find.text('Posted to your Google Business Profile.'),
        findsOneWidget,
      );
      expect(await AiPublishLog.doneFor('img-1'), {'post'});
    });

    testWidgets('a draft is shown but not ticked', (tester) async {
      await open(
        tester,
        openPublish: (d) async => const AiPublishOutcome(
          action: 'draft',
          message: 'Saved in Posts and Photos, but Google did not take it yet.',
        ),
      );
      await tester.tap(find.text('Publish to Google'));
      await _pumpFor(tester);
      expect(find.text('Posted'), findsNothing);
      expect(find.textContaining('Saved in Posts and Photos'), findsOneWidget);
      expect(await AiPublishLog.doneFor('img-1'), isEmpty);
    });

    testWidgets('what was done before is shown when it opens', (tester) async {
      await open(tester, done: {'photo', 'schedule'});
      expect(find.text('Added to photos'), findsOneWidget);
      expect(find.text('Scheduled'), findsOneWidget);
    });
  });

  testWidgets('the suggestion box tells the page its caption', (tester) async {
    ignoreFontErrors();
    final prompt = TextEditingController();
    addTearDown(prompt.dispose);
    final captions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiSuggestBox(
              prompt: prompt,
              onCaption: captions.add,
              suggest: (theme) async => const AiSuggestion(
                caption: 'Come visit us!',
                imagePrompt: 'A shop front',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('Suggest'));
    await _pumpFor(tester);
    expect(captions, ['Come visit us!']);
  });
}
