import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:review_flow/models/whatsapp_models.dart';
import 'package:review_flow/screens/send_location_sheet.dart';
import 'package:review_flow/screens/whatsapp_chat_screen.dart';
import 'package:review_flow/services/device_location.dart';
import 'package:review_flow/services/session.dart';
import 'package:review_flow/services/voice_recorder.dart';
import 'package:review_flow/widgets/voice_bubble.dart';
import 'package:review_flow/widgets/voice_recorder_bar.dart';

import 'test_helpers.dart';

/// A microphone that records nothing: it writes a few bytes where it is told.
class FakeRecorder implements VoiceRecorderPort {
  FakeRecorder({this.allowed = true, this.failToStart = false});

  bool allowed;
  bool failToStart;
  String? path;
  int started = 0;
  int cancelled = 0;
  bool disposed = false;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<void> start(String p) async {
    if (failToStart) throw StateError('no mic');
    started++;
    path = p;
    File(p).writeAsBytesSync([1, 2, 3, 4]);
  }

  @override
  Future<String?> stop() async => path;

  @override
  Future<void> cancel() async {
    cancelled++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class FakePlayer implements VoicePlayerPort {
  final pos = StreamController<Duration>.broadcast();
  final len = StreamController<Duration>.broadcast();
  final done = StreamController<void>.broadcast();
  final bad = StreamController<void>.broadcast();
  final played = <String>[];
  int paused = 0;
  bool throwOnPlay = false;

  @override
  Future<void> play(String url) async {
    if (throwOnPlay) throw StateError('cannot decode');
    played.add(url);
  }

  @override
  Future<void> pause() async {
    paused++;
  }

  @override
  Future<void> seek(Duration to) async {}

  @override
  Stream<Duration> get position => pos.stream;

  @override
  Stream<Duration> get duration => len.stream;

  @override
  Stream<void> get completed => done.stream;

  @override
  Stream<void> get failures => bad.stream;

  @override
  Future<void> dispose() async {}
}

Future<String> _tempPath(String name) async =>
    '${Directory.systemTemp.path}/w2_test_$name';

VoiceRecordingController _controller(
  FakeRecorder r, {
  int max = 600,
  VoidCallback? onLimit,
}) => VoiceRecordingController(
  recorder: r,
  pathFor: _tempPath,
  maxSeconds: max,
  onLimit: onLimit,
);

AppUser _user() => AppUser(
  id: '1',
  name: 'Asha',
  email: 'asha@example.com',
  permissions: null,
);

WaConversation _conversation() => WaConversation.fromJson({
  'id': 'conv-1',
  'status': 'open',
  'unread_count': 0,
  'window_open': true,
  'last_message_preview': 'Hello',
  'contact': {'id': 'c1', 'name': 'Priya', 'phone': '919876543210'},
});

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

void main() {
  group('clock and file name', () {
    test('seconds read as a clock', () {
      expect(voiceClock(0), '0:00');
      expect(voiceClock(7), '0:07');
      expect(voiceClock(75), '1:15');
      expect(voiceClock(600), '10:00');
      expect(voiceClock(-3), '0:00');
    });

    test('the file is named by the time and is m4a', () {
      expect(
        voiceFileName(DateTime(2026, 12, 4, 9, 5, 7)),
        'voice_20261204_090507.m4a',
      );
    });
  });

  group('VoiceRecordingController', () {
    test('no permission: nothing starts and it says so', () async {
      final r = FakeRecorder(allowed: false);
      final c = _controller(r);
      expect(await c.start(), VoiceStart.permissionDenied);
      expect(c.recording, isFalse);
      expect(r.started, 0);
      c.dispose();
    });

    test('a recorder that breaks reports failed', () async {
      final c = _controller(FakeRecorder(failToStart: true));
      expect(await c.start(), VoiceStart.failed);
      expect(c.recording, isFalse);
      c.dispose();
    });

    test('counts the seconds and returns the clip', () {
      fakeAsync((async) {
        final r = FakeRecorder();
        final c = _controller(r);
        c.start();
        async.flushMicrotasks();
        expect(c.recording, isTrue);
        async.elapse(const Duration(seconds: 5));
        expect(c.seconds, 5);

        VoiceClip? clip;
        c.finish().then((v) => clip = v);
        async.flushMicrotasks();
        expect(c.recording, isFalse);
        expect(clip, isNotNull);
        expect(clip!.seconds, 5);
        expect(clip!.path, r.path);
        c.dispose();
        File(r.path!).deleteSync();
      });
    });

    test('a slip of the finger is dropped', () {
      fakeAsync((async) {
        final r = FakeRecorder();
        final c = _controller(r);
        c.start();
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 400));
        VoiceClip? clip = const VoiceClip('x', 1);
        c.finish().then((v) => clip = v);
        async.flushMicrotasks();
        expect(clip, isNull);
        c.dispose();
        File(r.path!).deleteSync();
      });
    });

    test('cancel throws the recording away', () {
      fakeAsync((async) {
        final r = FakeRecorder();
        final c = _controller(r);
        c.start();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 3));
        c.cancel();
        async.flushMicrotasks();
        expect(c.recording, isFalse);
        expect(r.cancelled, 1);
        // The clock stops: nothing counts any more.
        async.elapse(const Duration(seconds: 5));
        expect(c.seconds, 3);
        c.dispose();
        File(r.path!).deleteSync();
      });
    });

    test('starting twice does not start two recordings', () {
      fakeAsync((async) {
        final r = FakeRecorder();
        final c = _controller(r);
        c.start();
        c.start();
        async.flushMicrotasks();
        expect(r.started, 1);
        c.dispose();
        File(r.path!).deleteSync();
      });
    });

    test('the limit is reported once it is reached', () {
      fakeAsync((async) {
        var hit = 0;
        final r = FakeRecorder();
        final c = _controller(r, max: 3, onLimit: () => hit++);
        c.start();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 3));
        expect(hit, 1);
        c.dispose();
        File(r.path!).deleteSync();
      });
    });

    test('closing the screen stops a running recording', () {
      fakeAsync((async) {
        final r = FakeRecorder();
        final c = _controller(r);
        c.start();
        async.flushMicrotasks();
        c.dispose();
        async.flushMicrotasks();
        expect(r.cancelled, 1);
        expect(r.disposed, isTrue);
        File(r.path!).deleteSync();
      });
    });
  });

  group('the location problem', () {
    LocationProblem? p(bool on, LocationPermission perm) =>
        locationProblemFor(serviceEnabled: on, permission: perm);

    test('allowed while in use or always: no problem', () {
      expect(p(true, LocationPermission.whileInUse), isNull);
      expect(p(true, LocationPermission.always), isNull);
    });

    test('the location switch off comes first, with a settings button', () {
      final x = p(false, LocationPermission.whileInUse)!;
      expect(x.kind, LocationProblemKind.serviceOff);
      expect(x.canOpenSettings, isTrue);
      expect(x.message, contains('switched off'));
    });

    test('said no once: asks the person to try again, no settings button', () {
      final x = p(true, LocationPermission.denied)!;
      expect(x.kind, LocationProblemKind.denied);
      expect(x.canOpenSettings, isFalse);
    });

    test('said no for good: send them to settings', () {
      final x = p(true, LocationPermission.deniedForever)!;
      expect(x.kind, LocationProblemKind.deniedForever);
      expect(x.canOpenSettings, isTrue);
      expect(x.message, contains('Google Maps link'));
    });

    test('a point is written the way the box reads it', () {
      expect(const DevicePoint(19.076, 72.8777).text, '19.07600, 72.87770');
      expect(
        const DevicePoint(-33.8688, 151.2093).text,
        '-33.86880, 151.20930',
      );
    });
  });

  group('VoiceRecorderBar', () {
    testWidgets('shows the time and the two buttons', (tester) async {
      await _view(tester);
      final r = FakeRecorder();
      final c = _controller(r);
      var sent = 0;
      var cancelled = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VoiceRecorderBar(
              controller: c,
              onSend: () => sent++,
              onCancel: () => cancelled++,
            ),
          ),
        ),
      );
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('Recording'), findsOneWidget);
      await tester.tap(find.byTooltip('Send voice message'));
      await tester.tap(find.byTooltip('Cancel recording'));
      expect(sent, 1);
      expect(cancelled, 1);
      c.dispose();
    });

    testWidgets('while uploading nothing can be pressed', (tester) async {
      await _view(tester);
      final c = _controller(FakeRecorder());
      var sent = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VoiceRecorderBar(
              controller: c,
              onSend: () => sent++,
              onCancel: () {},
              sending: true,
            ),
          ),
        ),
      );
      expect(find.text('Sending...'), findsOneWidget);
      await tester.tap(find.byTooltip('Send voice message'));
      expect(sent, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await _view(tester, size: const Size(320, 480));
      final c = _controller(FakeRecorder());
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: VoiceRecorderBar(
              controller: c,
              onSend: () {},
              onCancel: () {},
            ),
          ),
        ),
      );
      expectNoRealErrors(tester);
      c.dispose();
    });
  });

  group('VoiceBubble', () {
    Future<FakePlayer> pump(
      WidgetTester tester, {
      VoidCallback? external,
      bool throwOnPlay = false,
      double scale = 1,
      Size size = const Size(420, 800),
    }) async {
      await _view(tester, size: size);
      final player = FakePlayer()..throwOnPlay = throwOnPlay;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: VoiceBubble(
                url: 'https://x.test/a.m4a',
                createPlayer: () => player,
                onOpenExternally: external,
              ),
            ),
          ),
        ),
      );
      return player;
    }

    testWidgets('play, show the position and length, pause', (tester) async {
      final player = await pump(tester);
      expect(find.text('Voice message'), findsOneWidget);
      expect(find.byTooltip('Play voice message'), findsNothing);
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(player.played, ['https://x.test/a.m4a']);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      player.len.add(const Duration(seconds: 12));
      player.pos.add(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('0:03 / 0:12'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      expect(player.paused, 1);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('at the end it goes back to the start', (tester) async {
      final player = await pump(tester);
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      player.len.add(const Duration(seconds: 4));
      player.pos.add(const Duration(seconds: 4));
      await tester.pump();
      player.done.add(null);
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.text('0:00 / 0:04'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a sound the phone cannot play offers to open it', (
      tester,
    ) async {
      var opened = 0;
      await pump(tester, throwOnPlay: true, external: () => opened++);
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Cannot play here. Tap to open'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(opened, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an error from the phone while playing shows the same', (
      tester,
    ) async {
      final player = await pump(tester, external: () {});
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      player.bad.add(null);
      await tester.pump();
      expect(find.text('Cannot play here. Tap to open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      final player = await pump(tester, scale: 1.5, size: const Size(300, 300));
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      player.len.add(const Duration(minutes: 9, seconds: 59));
      player.pos.add(const Duration(minutes: 9, seconds: 58));
      await tester.pump();
      expectNoRealErrors(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('SendLocationSheet: my current location', () {
    Future<void> open(
      WidgetTester tester, {
      required Future<DevicePoint> Function() locate,
      Size size = const Size(420, 1000),
      double scale = 1,
    }) async {
      await _view(tester, size: size);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: SendLocationSheet(locate: locate)),
        ),
      );
    }

    testWidgets('fills the box with where the phone is', (tester) async {
      await open(
        tester,
        locate: () async => const DevicePoint(19.076, 72.8777),
      );
      expect(find.text('Use my current location'), findsOneWidget);
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('19.07600, 72.87770'), findsOneWidget);
      expect(find.text('Send location'), findsOneWidget);
    });

    testWidgets('shows what is wrong and a settings button when it helps', (
      tester,
    ) async {
      await open(
        tester,
        locate: () async => throw locationProblemFor(
          serviceEnabled: true,
          permission: LocationPermission.deniedForever,
        )!,
      );
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('turned off for Eydia'), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
    });

    testWidgets('a plain "no" has no settings button', (tester) async {
      await open(
        tester,
        locate: () async => throw locationProblemFor(
          serviceEnabled: true,
          permission: LocationPermission.denied,
        )!,
      );
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('needs permission'), findsOneWidget);
      expect(find.text('Open settings'), findsNothing);
    });

    testWidgets('any other failure is explained, not shown as a crash', (
      tester,
    ) async {
      await open(tester, locate: () async => throw StateError('boom'));
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.textContaining('Could not read your location'),
        findsOneWidget,
      );
    });

    testWidgets('while it looks, the button waits', (tester) async {
      final done = Completer<DevicePoint>();
      await open(tester, locate: () => done.future);
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      expect(find.text('Finding your location'), findsOneWidget);
      done.complete(const DevicePoint(1, 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Use my current location'), findsOneWidget);
    });

    testWidgets('fits a small phone at 1.5x text', (tester) async {
      await open(
        tester,
        locate: () async => throw locationProblemFor(
          serviceEnabled: false,
          permission: LocationPermission.denied,
        )!,
        size: const Size(320, 560),
        scale: 1.5,
      );
      await tester.tap(find.text('Use my current location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expectNoRealErrors(tester);
    });
  });

  group('the chat composer', () {
    setUp(() => Session.user.value = _user());
    tearDown(Session.clear);

    Future<FakeRecorder> pump(
      WidgetTester tester, {
      bool allowed = true,
      Future<WaMessage> Function(
        String id, {
        required List<int> bytes,
        required String filename,
      })?
      sendAudio,
    }) async {
      await _view(tester);
      final r = FakeRecorder(allowed: allowed);
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppChatScreen(
            conversation: _conversation(),
            voice: _controller(r),
            fetchMessages: (id, {String? cursor}) async => const WaMessagePage(
              items: [],
              hasMore: false,
              nextCursor: null,
            ),
            sendAudio: sendAudio,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      return r;
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expectNoRealErrors(tester);
    }

    testWidgets('a mic button when nothing is typed, send once there is text', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byTooltip('Record a voice message'), findsOneWidget);
      expect(find.byTooltip('Send message'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Hello');
      await tester.pump();
      expect(find.byTooltip('Send message'), findsOneWidget);
      expect(find.byTooltip('Record a voice message'), findsNothing);
      await leave(tester);
    });

    testWidgets('the mic button starts a recording and Cancel ends it', (
      tester,
    ) async {
      final r = await pump(tester);
      await tester.tap(find.byTooltip('Record a voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(r.started, 1);
      expect(find.byType(VoiceRecorderBar), findsOneWidget);
      expect(find.text('Recording'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('0:02'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel recording'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(VoiceRecorderBar), findsNothing);
      expect(find.byTooltip('Record a voice message'), findsOneWidget);
      expect(r.cancelled, 1);
      await leave(tester);
      File(r.path!).deleteSync();
    });

    testWidgets('no microphone permission: says so, with Settings', (
      tester,
    ) async {
      final r = await pump(tester, allowed: false);
      await tester.tap(find.byTooltip('Record a voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(r.started, 0);
      expect(find.byType(VoiceRecorderBar), findsNothing);
      expect(
        find.text('Allow the microphone for Eydia to send voice messages.'),
        findsOneWidget,
      );
      expect(find.text('Settings'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('send uploads the recording as audio', (tester) async {
      List<int>? gotBytes;
      String? gotName;
      final r = await pump(
        tester,
        sendAudio: (id, {required bytes, required filename}) async {
          gotBytes = bytes;
          gotName = filename;
          return WaMessage.fromJson({
            'id': 'm9',
            'direction': 'outbound',
            'type': 'audio',
            'status': 'sent',
            'body': '[Audio]',
          });
        },
      );
      await tester.tap(find.byTooltip('Record a voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 2));

      // File reading is real work, so it runs outside the fake clock.
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Send voice message'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(gotBytes, [1, 2, 3, 4]);
      expect(gotName, endsWith('.m4a'));
      expect(find.byType(VoiceRecorderBar), findsNothing);
      expect(File(r.path!).existsSync(), isFalse);
      await leave(tester);
    });

    testWidgets('a failed upload says why and offers Retry on the bubble', (
      tester,
    ) async {
      var tries = 0;
      final r = await pump(
        tester,
        sendAudio: (id, {required bytes, required filename}) async {
          tries++;
          throw StateError('offline');
        },
      );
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

      expect(tries, 1);
      // The note stays in the chat as a "Not sent" bubble with Retry.
      expect(find.textContaining('Not sent:'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      // The recording is kept so it is not lost.
      expect(File(r.path!).existsSync(), isTrue);
      expect(find.byTooltip('Record a voice message'), findsOneWidget);
      await leave(tester);
      // Leaving the chat removes the unsent recording from the phone.
      expect(File(r.path!).existsSync(), isFalse);
    });
  });
}
