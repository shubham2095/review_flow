import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/otp_login.dart';
import 'login/code_pills.dart';

/// The 6-digit code as two pills of three digits. Underneath sits one
/// invisible text field that takes the typing, paste and the phone's
/// one-time-code autofill, so it behaves like any text field; the pills only
/// show what it holds.
class OtpCodeBoxes extends StatelessWidget {
  const OtpCodeBoxes({
    super.key,
    required this.controller,
    required this.focusNode,
    this.enabled = true,
    this.hasError = false,
    this.checking = false,
    this.wrongCode,
    this.onChanged,
    this.length = kOtpCodeLength,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  /// Red pills and a shake, after a wrong code.
  final bool hasError;

  /// The code is being checked by the server.
  final bool checking;

  /// With [hasError]: the refused code, kept on show (in red) until the next
  /// digit is typed. The field itself is already empty by then.
  final String? wrongCode;
  final ValueChanged<String>? onChanged;
  final int length;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 58,
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([controller, focusNode]),
            builder: (context, _) {
              final text = hasError && wrongCode != null
                  ? wrongCode!
                  : controller.text;
              return CodePills(
                value: text,
                length: length,
                active: focusNode.hasFocus && enabled,
                state: hasError
                    ? CodePillsState.error
                    : (checking
                          ? CodePillsState.checking
                          : CodePillsState.idle),
              );
            },
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: Semantics(
                label: 'Verification code, $length digits',
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  enableInteractiveSelection: false,
                  showCursor: false,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(length),
                  ],
                  onChanged: onChanged,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
