import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/whatsapp_chat_screen.dart';
import 'package:review_flow/screens/whatsapp_contacts_screen.dart';
import 'package:review_flow/screens/whatsapp_inbox_screen.dart';
import 'package:review_flow/services/push_service.dart';
import 'package:review_flow/services/session.dart';
import 'package:review_flow/services/voice_recorder.dart';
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

WaContactRecord _person(String id, String name, {String tags = ''}) =>
    WaContactRecord.fromJson({
      'id': id,
      'name': name,
      'phone': '919876543210',
      'wa_id': '919876543210',
      'tag_list': tags,
    });

WaConversation _chat(String id, String name, {int unread = 0}) =>
    WaConversation.fromJson({
      'id': id,
      'status': 'open',
      'unread_count': unread,
      'window_open': true,
      'last_message_preview': 'Hello',
      'last_message_at': '2026-12-24T09:05:00',
      'contact': {'id': 'c-$id', 'name': name, 'phone': '919876543210'},
    });

/// A microphone whose stop() waits until the test lets it finish.
class _SlowRecorder implements VoiceRecorderPort {
  final release = Completer<void>();
  String? path;
  int stops = 0;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start(String p) async {
    path = p;
    File(p).writeAsBytesSync([1, 2, 3, 4]);
  }

  @override
  Future<String?> stop() async {
    stops++;
    await release.future;
    return path;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'bug 3: logout drops the phone token even when the server call fails',
    () {
      final realServer = PushService.serverDelete;
      final realDevice = PushService.deviceTokenDelete;
      late List<String> serverCalls;
      late int deviceCalls;

      setUp(() {
        serverCalls = [];
        deviceCalls = 0;
        PushService.deviceTokenDelete = () async => deviceCalls++;
      });
      tearDown(() {
        PushService.serverDelete = realServer;
        PushService.deviceTokenDelete = realDevice;
      });

      test(
        'offline: the server call fails, the phone token is still removed',
        () async {
          SharedPreferences.setMockInitialValues({'push_token': 'tok-1'});
          PushService.serverDelete = (t) async {
            serverCalls.add(t);
            throw const SocketException('offline');
          };
          await PushService.unregister();
          expect(serverCalls, ['tok-1']);
          expect(deviceCalls, 1);
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getString('push_token'), isNull);
        },
      );

      test('online: both the server and the phone are told', () async {
        SharedPreferences.setMockInitialValues({'push_token': 'tok-2'});
        PushService.serverDelete = (t) async => serverCalls.add(t);
        await PushService.unregister();
        expect(serverCalls, ['tok-2']);
        expect(deviceCalls, 1);
      });

      test(
        'even a broken phone token delete does not stop the cleanup',
        () async {
          SharedPreferences.setMockInitialValues({'push_token': 'tok-3'});
          PushService.serverDelete = (t) async => serverCalls.add(t);
          PushService.deviceTokenDelete = () async =>
              throw StateError('fcm down');
          await PushService.unregister();
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getString('push_token'), isNull);
        },
      );

      test(
        'no saved token: the server is not called, the phone still is',
        () async {
          SharedPreferences.setMockInitialValues({});
          PushService.serverDelete = (t) async => serverCalls.add(t);
          await PushService.unregister();
          expect(serverCalls, isEmpty);
          expect(deviceCalls, 1);
        },
      );

      test('session expired: forgetDevice never calls the server', () async {
        SharedPreferences.setMockInitialValues({'push_token': 'tok-4'});
        PushService.serverDelete = (t) async => serverCalls.add(t);
        await PushService.forgetDevice();
        expect(serverCalls, isEmpty);
        expect(deviceCalls, 1);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('push_token'), isNull);
      });
    },
  );

  group('bug 4: a failed next page does not retry in a loop', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      Session.user.value = _user();
    });
    tearDown(Session.clear);

    testWidgets('Contacts with a tag: one failed try, then Try again', (
      tester,
    ) async {
      await _view(tester);
      var pageTwoCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppContactsScreen(
            embedded: true,
            fetchPage:
                ({
                  String search = '',
                  bool hot = false,
                  bool blocked = false,
                  bool optedOut = false,
                  int page = 1,
                }) async {
                  if (page > 1) {
                    pageTwoCalls++;
                    throw const SocketException('offline');
                  }
                  return WaContactPage(
                    items: [_person('1', 'Rahul', tags: 'vip')],
                    page: 1,
                    lastPage: 3,
                    total: 30,
                  );
                },
            loadTags: () async => const [WaTag(id: 't1', name: 'vip')],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.byTooltip('Filter by tag'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('vip').last);
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pageTwoCalls, 1, reason: 'one try, then it waits');
      expect(find.text('Could not load more. Try again'), findsOneWidget);
      expect(find.text('Rahul'), findsOneWidget);

      await tester.tap(find.text('Could not load more. Try again'));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pageTwoCalls, 2, reason: 'only the tap tries again');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Inbox Unread filter: one failed try, then Try again', (
      tester,
    ) async {
      await _view(tester, size: const Size(900, 1100));
      var pageTwoCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppInboxScreen(
            embedded: true,
            fetchPage:
                ({String search = '', String? status, int page = 1}) async {
                  if (page > 1) {
                    pageTwoCalls++;
                    throw const SocketException('offline');
                  }
                  // Nothing unread on the first page, so Unread looks empty.
                  return WaConversationPage(
                    items: [_chat('1', 'Priya'), _chat('2', 'Ravi')],
                    page: 1,
                    lastPage: 3,
                  );
                },
            loadAgents: () async => const [],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('Unread'));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pageTwoCalls, 1, reason: 'one try, then it waits');
      expect(find.text('Could not load more chats'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pageTwoCalls, 2, reason: 'only the tap tries again');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('bug 5: a second tap on Send voice message is ignored', () {
    testWidgets('one upload and no "too short" message', (tester) async {
      await _view(tester);
      final r = _SlowRecorder();
      var uploads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppChatScreen(
            conversation: WaConversation.fromJson({
              'id': 'conv-1',
              'status': 'open',
              'unread_count': 0,
              'window_open': true,
              'last_message_preview': 'Hello',
              'contact': {'id': 'c1', 'name': 'Priya', 'phone': '919876543210'},
            }),
            voice: VoiceRecordingController(
              recorder: r,
              pathFor: (n) async => '${Directory.systemTemp.path}/b1_$n',
            ),
            sendAudio: (id, {required bytes, required filename}) async {
              uploads++;
              return WaMessage.fromJson({
                'id': 'm$uploads',
                'direction': 'outbound',
                'type': 'audio',
                'status': 'sent',
                'body': '[Audio]',
              });
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Record a voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 2));

      // Two quick taps while the recorder is still stopping.
      await tester.tap(find.byTooltip('Send voice message'));
      await tester.pump();
      await tester.tap(find.byTooltip('Send voice message'));
      await tester.pump();
      expect(r.stops, 1, reason: 'the second tap never reaches the recorder');

      r.release.complete();
      // The file is read for real, so give it real time between frames.
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(uploads, 1);
      expect(find.textContaining('too short'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
