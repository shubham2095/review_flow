import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/voice_recorder.dart' show voiceClock;
import '../theme/brand.dart';

/// A sound player, as far as the chat needs it. The real one wraps the
/// `audioplayers` package; tests use a stand-in.
abstract class VoicePlayerPort {
  Future<void> play(String url);
  Future<void> pause();
  Future<void> seek(Duration to);
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Stream<void> get completed;

  /// The phone could not play the sound (a format it does not know).
  Stream<void> get failures;
  Future<void> dispose();
}

class AudioplayersPlayer implements VoicePlayerPort {
  AudioplayersPlayer() {
    // The native side reports a sound it cannot decode as an error event.
    _logs = _player.onLog.listen(
      (_) {},
      onError: (Object _) => _failures.add(null),
    );
  }

  final AudioPlayer _player = AudioPlayer();
  final StreamController<void> _failures = StreamController<void>.broadcast();
  late final StreamSubscription<String> _logs;

  @override
  Future<void> play(String url) => _player.play(UrlSource(url));

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration to) => _player.seek(to);

  @override
  Stream<Duration> get position => _player.onPositionChanged;

  @override
  Stream<Duration> get duration => _player.onDurationChanged;

  @override
  Stream<void> get completed => _player.onPlayerComplete;

  @override
  Stream<void> get failures => _failures.stream;

  @override
  Future<void> dispose() async {
    await _logs.cancel();
    await _failures.close();
    await _player.dispose();
  }
}

/// A voice message or other audio in the chat: play and pause, the position,
/// the length. Only one plays at a time; starting another stops this one.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({
    super.key,
    required this.url,
    this.createPlayer,
    this.onOpenExternally,
  });

  final String url;

  /// What to do when this phone cannot play the sound itself (an iPhone cannot
  /// play the Opus voice notes customers send from Android): hand the file to
  /// another app.
  final VoidCallback? onOpenExternally;

  /// Makes the player when the first Play is pressed; replaceable in tests.
  final VoicePlayerPort Function()? createPlayer;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  /// The bubble that is playing now (the only one that may).
  static _VoiceBubbleState? _active;

  VoicePlayerPort? _player;
  final _subs = <StreamSubscription<Object?>>[];
  bool _playing = false;
  bool _loading = false;
  bool _failed = false;
  Duration _position = Duration.zero;
  Duration _length = Duration.zero;

  Future<void> _toggle() async {
    if (_loading) return;
    if (_failed && widget.onOpenExternally != null) {
      widget.onOpenExternally!();
      return;
    }
    if (_playing) {
      await _player?.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    // Starting here stops whichever other note was playing.
    final other = _active;
    if (other != null && other != this) await other._stop();
    _active = this;

    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      _player ??= _make();
      await _player!.play(widget.url);
      if (!mounted) return;
      setState(() {
        _playing = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _loading = false;
        _failed = true;
      });
    }
  }

  VoicePlayerPort _make() {
    final p = (widget.createPlayer ?? AudioplayersPlayer.new)();
    _subs
      ..add(
        p.position.listen((d) {
          if (mounted) setState(() => _position = d);
        }),
      )
      ..add(
        p.duration.listen((d) {
          if (mounted) setState(() => _length = d);
        }),
      )
      ..add(
        p.failures.listen((_) {
          if (mounted) {
            setState(() {
              _playing = false;
              _loading = false;
              _failed = true;
            });
          }
        }),
      )
      ..add(
        p.completed.listen((_) {
          if (mounted) {
            setState(() {
              _playing = false;
              _position = Duration.zero;
            });
          }
        }),
      );
    return p;
  }

  Future<void> _stop() async {
    try {
      await _player?.pause();
    } catch (_) {}
    if (mounted) setState(() => _playing = false);
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _length.inMilliseconds;
    final fraction = total <= 0
        ? 0.0
        : (_position.inMilliseconds / total).clamp(0.0, 1.0);
    final label = _failed
        ? (widget.onOpenExternally != null
              ? 'Cannot play here. Tap to open'
              : 'Could not play this')
        : (total > 0
              ? '${voiceClock(_position.inSeconds)} / '
                    '${voiceClock(_length.inSeconds)}'
              : 'Voice message');
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: _playing ? 'Pause voice message' : 'Play voice message',
            excludeSemantics: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _toggle,
              child: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: brand,
                  shape: BoxShape.circle,
                ),
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 5,
                    backgroundColor: track,
                    color: brand,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: _failed ? bad : muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
