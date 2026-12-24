import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/voice_recorder.dart';
import '../theme/brand.dart';

/// What the chat shows in place of the message box while a voice message is
/// being recorded: throw it away, the running time, and send.
class VoiceRecorderBar extends StatelessWidget {
  const VoiceRecorderBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onCancel,
    this.sending = false,
  });

  final VoiceRecordingController controller;
  final VoidCallback onSend;
  final VoidCallback onCancel;

  /// The note is being uploaded: nothing else can be pressed.
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(4, 8, 8, 8 + bottom),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final clock = voiceClock(controller.seconds);
          return Row(
            children: [
              IconButton(
                tooltip: 'Cancel recording',
                onPressed: sending ? null : onCancel,
                icon: const Icon(Icons.delete_outline_rounded, color: bad),
              ),
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: false,
                  label: 'Recording a voice message, $clock',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: bad,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          clock,
                          maxLines: 1,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        flex: 3,
                        child: Text(
                          sending ? 'Sending...' : 'Recording',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            color: muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Send voice message',
                onPressed: sending ? null : onSend,
                icon: sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 20),
              ),
            ],
          );
        },
      ),
    );
  }
}
