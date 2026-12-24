import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// The microphone, as far as the chat needs it. The real one wraps the
/// `record` package; tests use a stand-in.
abstract class VoiceRecorderPort {
  /// Asks for the microphone permission when it has not been decided yet.
  Future<bool> hasPermission();

  Future<void> start(String path);

  /// Stops and returns the file written, or null.
  Future<String?> stop();

  Future<void> cancel();
  Future<void> dispose();
}

/// The `record` package: AAC in an .m4a file, which WhatsApp accepts as audio.
/// 64 kbps mono is clear for speech and about half a megabyte a minute.
class RecordPackageRecorder implements VoiceRecorderPort {
  final AudioRecorder _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start(String path) => _recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 64000,
      sampleRate: 44100,
      numChannels: 1,
    ),
    path: path,
  );

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// A recording that is finished: where it is and how long it ran.
class VoiceClip {
  const VoiceClip(this.path, this.seconds);

  final String path;
  final int seconds;
}

enum VoiceStart { started, permissionDenied, failed }

/// "0:07", "12:30": seconds as a clock.
String voiceClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// "voice_20261224_140507.m4a".
String voiceFileName(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'voice_${t.year}${two(t.month)}${two(t.day)}_'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}.m4a';
}

/// Records one voice message at a time: start, then [finish] to keep it or
/// [cancel] to throw it away. Tells its listeners every second while it runs.
class VoiceRecordingController extends ChangeNotifier {
  VoiceRecordingController({
    VoiceRecorderPort? recorder,
    Future<String> Function(String fileName)? pathFor,
    this.maxSeconds = 600,
    this.minSeconds = 1,
    this.onLimit,
  }) : _recorder = recorder ?? RecordPackageRecorder(),
       _pathFor = pathFor ?? _tempPath;

  static Future<String> _tempPath(String name) async {
    final dir = await getTemporaryDirectory();
    return '${dir.path}/$name';
  }

  final VoiceRecorderPort _recorder;
  final Future<String> Function(String fileName) _pathFor;

  /// A note is stopped by itself after this long (the server takes 16 MB).
  final int maxSeconds;

  /// Anything shorter is treated as a slip of the finger.
  final int minSeconds;

  /// Called when [maxSeconds] is reached and the recording was stopped.
  final VoidCallback? onLimit;

  Timer? _timer;
  bool _recording = false;
  bool _busy = false;
  int _seconds = 0;
  String? _path;
  bool _disposed = false;

  bool get recording => _recording;
  int get seconds => _seconds;

  Future<VoiceStart> start() async {
    if (_recording || _busy) return VoiceStart.started;
    _busy = true;
    try {
      if (!await _recorder.hasPermission()) return VoiceStart.permissionDenied;
      final path = await _pathFor(voiceFileName(DateTime.now()));
      await _recorder.start(path);
      _path = path;
      _seconds = 0;
      _recording = true;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _notify();
      return VoiceStart.started;
    } catch (_) {
      return VoiceStart.failed;
    } finally {
      _busy = false;
    }
  }

  void _tick() {
    if (!_recording) return;
    _seconds++;
    _notify();
    if (_seconds >= maxSeconds) {
      onLimit?.call();
    }
  }

  /// Stops and returns the clip, or null when it was too short (the file is
  /// removed) or nothing was recorded.
  Future<VoiceClip?> finish() async {
    if (!_recording) return null;
    final seconds = _seconds;
    _stopTimer();
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {
      path = null;
    }
    path ??= _path;
    _recording = false;
    _path = null;
    _notify();
    if (path == null || seconds < minSeconds) return null;
    return VoiceClip(path, seconds);
  }

  /// Throws the recording away.
  Future<void> cancel() async {
    if (!_recording) return;
    _stopTimer();
    _recording = false;
    _path = null;
    _notify();
    try {
      await _recorder.cancel();
    } catch (_) {
      // Nothing to clean up if the recorder had already stopped.
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimer();
    if (_recording) {
      _recording = false;
      unawaited(_recorder.cancel().catchError((_) {}));
    }
    unawaited(_recorder.dispose().catchError((_) {}));
    super.dispose();
  }
}
