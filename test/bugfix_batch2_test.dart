import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_chat_screen.dart';
import 'package:review_flow/screens/whatsapp_inbox_screen.dart';
import 'package:review_flow/services/api_service.dart';
import 'package:review_flow/services/session.dart';
import 'package:review_flow/services/voice_recorder.dart';
import 'package:review_flow/widgets/voice_bubble.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

Future<void> _view(
  WidgetTester tester, {
  Size size = const Size(420, 1000),
}) async {
  ignoreFontErrors();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

AppUser _user() => AppUser(
  id: '1',
  name: 'Asha',
  email: 'asha@example.com',
  permissions: null,
);

WaConversation _chat(String id, String name) => WaConversation.fromJson({
  'id': id,
  'status': 'open',
  'unread_count': 0,
  'window_open': true,
  'last_message_preview': 'Hello',
  'last_message_at': '2026-12-24T09:05:00',
  'contact': {'id': 'c-$id', 'name': name, 'phone': '919876543210'},
});

WaMessage _msg(String id, {String type = 'text', String url = ''}) =>
    WaMessage.fromJson({
      'id': id,
      'direction': 'outbound',
      'type': type,
      'status': 'sent',
      'body': type == 'text' ? 'Text $id' : '[Audio]',
      'created_at': '2026-12-24T10:0${id.length}:00',
      if (type == 'audio')
        'attachments': [
          {'type': 'audio', 'mime_type': 'audio/mp4', 'url': url},
        ],
    });

class _FakeRecorder implements VoiceRecorderPort {
  String? path;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start(String p) async {
    path = p;
    File(p).writeAsBytesSync([1, 2, 3, 4]);
  }

  @override
  Future<String?> stop() async => path;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

WaConversation _conversation() => WaConversation.fromJson({
  'id': 'conv-1',
  'status': 'open',
  'unread_count': 0,
  'window_open': true,
  'last_message_preview': 'Hello',
  'contact': {'id': 'c1', 'name': 'Priya', 'phone': '919876543210'},
});

/// The chat list (the filter chips scroll sideways, this one does not).
final _vertical = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bug 2: a refresh that cannot reach the server keeps the session', () {
    final store = <String, String>{};
    late int expiredBefore;

    setUp(() {
      store
        ..clear()
        ..['eydia_jwt'] = 'old-token';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (call) async {
              final args = (call.arguments as Map?) ?? {};
              final key = args['key'] as String?;
              switch (call.method) {
                case 'read':
                  return store[key];
                case 'write':
                  store[key!] = args['value'] as String;
                  return null;
                case 'delete':
                  store.remove(key);
                  return null;
              }
              return null;
            },
          );
      expiredBefore = ApiService.sessionExpired.value;
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            null,
          );
    });

    http.Response json(int status, Map<String, dynamic> body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    Future<Object?> call(
      FutureOr<http.Response> Function(http.Request r) refresh,
      List<String> seenAuth,
    ) async {
      final client = MockClient((r) async {
        if (r.url.path.endsWith('/auth/refresh')) return refresh(r);
        seenAuth.add(r.headers['Authorization'] ?? '');
        if (r.headers['Authorization'] == 'Bearer fresh-token') {
          return json(200, {
            'success': true,
            'data': {'ok': true},
          });
        }
        return json(401, {'success': false, 'message': 'Unauthenticated.'});
      });
      return http.runWithClient(() async {
        try {
          return await ApiService.instance.post('/things');
        } catch (e) {
          return e;
        }
      }, () => client);
    }

    test(
      'no network during the refresh: error shown, still signed in',
      () async {
        final seen = <String>[];
        final r = await call(
          (_) => throw http.ClientException('offline'),
          seen,
        );
        expect(r, isA<ApiException>());
        expect((r as ApiException).isOffline, isTrue);
        expect(store['eydia_jwt'], 'old-token');
        expect(ApiService.sessionExpired.value, expiredBefore);
      },
    );

    test('timeout during the refresh: still signed in', () async {
      final r = await call((_) => throw TimeoutException('slow'), []);
      expect((r as ApiException).code, 'timeout');
      expect(store['eydia_jwt'], 'old-token');
      expect(ApiService.sessionExpired.value, expiredBefore);
    });

    test('server error during the refresh: still signed in', () async {
      final r = await call(
        (_) => json(503, {'success': false, 'message': 'down'}),
        [],
      );
      expect(r, isA<ApiException>());
      expect((r as ApiException).isUnreachable, isTrue);
      expect(store['eydia_jwt'], 'old-token');
      expect(ApiService.sessionExpired.value, expiredBefore);
    });

    test('the server refuses the refresh (401): the session ends', () async {
      final r = await call(
        (_) => json(401, {'success': false, 'message': 'Token expired'}),
        [],
      );
      expect((r as ApiException).isUnauthorized, isTrue);
      expect(store.containsKey('eydia_jwt'), isFalse);
      expect(ApiService.sessionExpired.value, expiredBefore + 1);
    });

    test('the server refuses the refresh (403): the session ends', () async {
      await call((_) => json(403, {'success': false, 'message': 'no'}), []);
      expect(store.containsKey('eydia_jwt'), isFalse);
      expect(ApiService.sessionExpired.value, expiredBefore + 1);
    });

    test('a good refresh saves the new token and retries the call', () async {
      final seen = <String>[];
      final r = await call(
        (_) => json(200, {
          'success': true,
          'data': {'token': 'fresh-token'},
        }),
        seen,
      );
      expect(r, isA<Map>());
      expect(seen, ['Bearer old-token', 'Bearer fresh-token']);
      expect(store['eydia_jwt'], 'fresh-token');
      expect(ApiService.sessionExpired.value, expiredBefore);
    });
  });

  group('bug 6: chat rows keep their own state when a message arrives', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = _user();
    });
    tearDown(Session.clear);

    testWidgets('the first voice message stays the first one', (tester) async {
      await _view(tester);
      var arrived = false;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppChatScreen(
            conversation: _conversation(),
            fetchMessages: (id, {String? cursor}) async => WaMessagePage(
              items: [
                if (arrived) _msg('m33'),
                _msg('m2', type: 'audio', url: 'https://x/two.m4a'),
                _msg('m1', type: 'audio', url: 'https://x/one.m4a'),
              ],
              hasMore: false,
              nextCursor: null,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      Finder bubble(String url) =>
          find.byWidgetPredicate((w) => w is VoiceBubble && w.url == url);
      final before = tester.state(bubble('https://x/one.m4a'));

      arrived = true;
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Text m33'), findsOneWidget);
      final after = tester.state(bubble('https://x/one.m4a'));
      expect(identical(before, after), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('bug 7: a voice message that failed stays in the chat', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = _user();
    });
    tearDown(Session.clear);

    Future<_FakeRecorder> openAndFail(
      WidgetTester tester, {
      required Future<WaMessage> Function(
        String id, {
        required List<int> bytes,
        required String filename,
      })
      send,
    }) async {
      await _view(tester);
      final r = _FakeRecorder();
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppChatScreen(
            conversation: _conversation(),
            voice: VoiceRecordingController(
              recorder: r,
              pathFor: (n) async => '${Directory.systemTemp.path}/b2_$n',
            ),
            fetchMessages: (id, {String? cursor}) async => WaMessagePage(
              items: [_msg('m1')],
              hasMore: false,
              nextCursor: null,
            ),
            sendAudio: send,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Record a voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Send voice message'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return r;
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('after the toast goes it can still be retried', (tester) async {
      var tries = 0;
      final r = await openAndFail(
        tester,
        send: (id, {required bytes, required filename}) async {
          tries++;
          if (tries == 1) throw StateError('offline');
          return _msg('m9', type: 'audio');
        },
      );
      expect(tries, 1);
      // The toast times out; the bubble does not.
      await tester.pump(const Duration(seconds: 12));
      expect(find.textContaining('Not sent:'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await settle(tester);
      expect(tries, 2);
      expect(find.textContaining('Not sent:'), findsNothing);
      expect(File(r.path!).existsSync(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Delete throws the note away and removes the file', (
      tester,
    ) async {
      var tries = 0;
      final r = await openAndFail(
        tester,
        send: (id, {required bytes, required filename}) async {
          tries++;
          throw StateError('offline');
        },
      );
      expect(find.textContaining('Not sent:'), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.tap(find.text('Delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Not sent:'), findsNothing);
      expect(tries, 1);
      expect(File(r.path!).existsSync(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('the Inbox list and report', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = _user();
    });
    tearDown(Session.clear);

    testWidgets('bug 8: a new chat does not push one out of the list', (
      tester,
    ) async {
      await _view(tester, size: const Size(900, 420));
      var arrived = false;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppInboxScreen(
            embedded: true,
            loadAgents: () async => const [],
            fetchPage:
                ({String search = '', String? status, int page = 1}) async {
                  final all = [
                    'Alpha',
                    'Bravo',
                    'Charlie',
                    'Delta',
                    'Echo',
                    'Foxtrot',
                  ];
                  final names = arrived ? ['Xray', ...all] : all;
                  final slice = names.skip((page - 1) * 3).take(3).toList();
                  return WaConversationPage(
                    items: [for (final n in slice) _chat(n.toLowerCase(), n)],
                    page: page,
                    lastPage: (names.length / 3).ceil(),
                  );
                },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      // Scroll down so the second page loads.
      await tester.drag(_vertical.first, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.scrollUntilVisible(
        find.text('Foxtrot'),
        200,
        scrollable: _vertical.first,
      );

      arrived = true;
      await tester.pump(const Duration(seconds: 13));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.drag(_vertical.first, const Offset(0, 5000));
      await tester.pump(const Duration(milliseconds: 300));
      for (final n in [
        'Xray',
        'Alpha',
        'Bravo',
        'Charlie',
        'Delta',
        'Echo',
        'Foxtrot',
      ]) {
        await tester.scrollUntilVisible(
          find.text(n),
          200,
          scrollable: _vertical.first,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    Future<({List<String> shared, List<int> pages})> openReport(
      WidgetTester tester, {
      required bool failOnPageTwo,
    }) async {
      await _view(tester, size: const Size(900, 1100));
      final shared = <String>[];
      final pages = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppInboxScreen(
            embedded: true,
            loadAgents: () async => const [],
            share:
                ({
                  required String fileName,
                  required String content,
                  String mimeType = 'text/csv',
                  String? subject,
                  Rect? origin,
                }) async => shared.add(content),
            fetchPage:
                ({String search = '', String? status, int page = 1}) async {
                  pages.add(page);
                  if (failOnPageTwo && page == 2) {
                    throw const SocketException('offline');
                  }
                  const names = ['Alpha', 'Bravo', 'Charlie', 'Delta', 'Echo'];
                  final slice = names.skip((page - 1) * 2).take(2).toList();
                  return WaConversationPage(
                    items: [for (final n in slice) _chat(n.toLowerCase(), n)],
                    page: page,
                    lastPage: 3,
                  );
                },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.byTooltip('Download chat report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      return (shared: shared, pages: pages);
    }

    testWidgets('bug 9: the report has every page', (tester) async {
      final r = await openReport(tester, failOnPageTwo: false);
      expect(r.shared, hasLength(1));
      for (final n in ['Alpha', 'Bravo', 'Charlie', 'Delta', 'Echo']) {
        expect(r.shared.single, contains(n));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('bug 9: a page that fails stops the report with a message', (
      tester,
    ) async {
      final r = await openReport(tester, failOnPageTwo: true);
      expect(r.shared, isEmpty);
      expect(find.textContaining('No internet connection'), findsOneWidget);
      // One try at page 2 for the report, not sixty.
      expect(r.pages.where((p) => p == 2).length, lessThanOrEqualTo(2));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
