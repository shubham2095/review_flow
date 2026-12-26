import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/otp_login.dart';
import 'login/arrow_action.dart';
import 'login/login_palette.dart';
import 'login/soft_surface.dart';
import 'otp_code_boxes.dart';

typedef OtpVerify =
    Future<void> Function(String phone, String code, {required bool register});

const _whatsappGreen = Color(0xFF25D366);

/// Sign in with a mobile number: type the number, get a 6-digit code on
/// WhatsApp, type the code. [register] is for a new number (the server then
/// makes the account); without it only numbers that already have an account
/// get in. [request] and [verify] are the server calls, replaceable in tests.
class OtpSignInForm extends StatefulWidget {
  const OtpSignInForm({
    super.key,
    required this.onSignedIn,
    this.register = false,
    OtpRequest? request,
    OtpVerify? verify,
  }) : request = request ?? _defaultRequest,
       verify = verify ?? _defaultVerify;

  final VoidCallback onSignedIn;
  final bool register;
  final OtpRequest request;
  final OtpVerify verify;

  static Future<OtpRequestResult> _defaultRequest(
    String phone, {
    required bool register,
  }) => AuthService.requestOtp(phone, register: register);

  static Future<void> _defaultVerify(
    String phone,
    String code, {
    required bool register,
  }) => AuthService.verifyOtp(phone, code, register: register);

  @override
  State<OtpSignInForm> createState() => _OtpSignInFormState();
}

/// Shows the number as "98765 43210" while it is typed, and cleans a pasted
/// "+91 ..." down to the ten digits (the +91 is already in front of the field).
class _PhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    int digits(String s) => s.replaceAll(RegExp(r'\D'), '').length;
    final pasted = digits(newValue.text) - digits(oldValue.text) > 1;
    final text = formatPhoneInput(newValue.text, pasted: pasted);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _OtpSignInFormState extends State<OtpSignInForm> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  /// The number the code was sent to (country code first, digits only). Null
  /// while the number is still being typed.
  String? _sentTo;
  bool _busy = false;

  /// The code is with the server (as opposed to a code being asked for).
  bool _checking = false;
  String? _phoneError;
  String? _notice;
  bool _noticeIsError = true;

  /// The last code was refused: the boxes show red until the next digit.
  bool _codeWrong = false;

  /// The refused code, shown in red until the next digit.
  String? _wrongCode;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = kOtpResendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _cooldown = _cooldown > 0 ? _cooldown - 1 : 0);
      if (_cooldown == 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    final full = normalizeOtpPhone(_phone.text);
    if (full == null) {
      HapticFeedback.mediumImpact();
      setState(
        () => _phoneError =
            'Enter your 10-digit mobile number, like 98765 43210.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _phoneError = null;
      _notice = null;
    });
    try {
      final result = await widget.request(full, register: widget.register);
      if (!mounted) return;
      final firstSend = _sentTo == null;
      setState(() {
        _busy = false;
        _sentTo = full;
        _codeWrong = false;
        _wrongCode = null;
        _noticeIsError = false;
        // A development server echoes the code so it can be tested without
        // WhatsApp; a real one never does.
        _notice = result.devCode != null
            ? 'Test code: ${result.devCode}'
            : (firstSend ? null : 'A new code is on its way.');
      });
      _code.clear();
      _startCooldown();
      if (firstSend) {
        // The code boxes appear on the next frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _codeFocus.requestFocus();
        });
      }
    } catch (e) {
      if (!mounted) return;
      final error = friendlyException(e);
      setState(() {
        _busy = false;
        _noticeIsError = true;
        _notice = otpErrorMessage(error);
      });
    }
  }

  Future<void> _verify() async {
    final to = _sentTo;
    final code = _code.text;
    if (_busy || to == null || !otpCodeComplete(code)) return;
    setState(() {
      _busy = true;
      _checking = true;
      _notice = null;
    });
    try {
      await widget.verify(to, code, register: widget.register);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _checking = false;
      });
      widget.onSignedIn();
    } catch (e) {
      if (!mounted) return;
      final error = friendlyException(e);
      // A wrong code is retyped from scratch; a network problem keeps it.
      final refused = error.statusCode == 422;
      if (refused) {
        _code.clear();
        HapticFeedback.mediumImpact();
      }
      setState(() {
        _busy = false;
        _checking = false;
        _codeWrong = refused;
        _wrongCode = refused ? code : null;
        _noticeIsError = true;
        _notice = otpErrorMessage(error);
      });
      if (refused) _codeFocus.requestFocus();
    }
  }

  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _sentTo = null;
      _cooldown = 0;
      _notice = null;
      _codeWrong = false;
      _wrongCode = null;
      _code.clear();
    });
  }

  /// A digit was typed, pasted or autofilled.
  void _codeChanged(String value) {
    setState(() {
      _codeWrong = false;
      _wrongCode = null;
    });
    // Sign in as soon as the last digit is in.
    if (otpCodeComplete(value)) _verify();
  }

  /// Puts the code from the clipboard (for example copied from the WhatsApp
  /// message) into the field.
  Future<void> _paste() async {
    if (_busy) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    // A whole message is fine: the first run of six digits is the code.
    var code =
        RegExp('\\d{$kOtpCodeLength}').firstMatch(text)?.group(0) ??
        text.replaceAll(RegExp(r'\D'), '');
    if (code.length > kOtpCodeLength) code = code.substring(0, kOtpCodeLength);
    if (code.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'There is no code to paste. Copy it from WhatsApp first.';
      });
      return;
    }
    _code.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _codeChanged(code);
  }

  /// Colour of the small text buttons.
  Color get _link => _p.isDark ? _p.accent : _p.accentDeep;

  LoginPalette get _p => LoginTheme.of(context);

  TextStyle _text(double size, {FontWeight? weight, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? _p.textMuted,
        height: 1.4,
      );

  @override
  Widget build(BuildContext context) {
    final sentTo = _sentTo;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOut,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: sentTo == null
            ? KeyedSubtree(key: const ValueKey('number'), child: _numberStep())
            : KeyedSubtree(
                key: const ValueKey('code'),
                child: _codeStep(sentTo),
              ),
      ),
    );
  }

  Widget _numberStep() {
    final hint = widget.register
        ? "We'll send a 6-digit code on WhatsApp. You can add your business "
              'name and email later, from your profile.'
        : "We'll send a 6-digit code on WhatsApp.";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftSurface(
          inset: true,
          radius: 22,
          padding: const EdgeInsets.only(left: 16, right: 10),
          child: Row(
            children: [
              Icon(Icons.phone_iphone_rounded, size: 20, color: _p.textMuted),
              const SizedBox(width: 8),
              Text(
                '+91',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _p.text,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 1,
                height: 24,
                color: _p.textMuted.withValues(alpha: 0.35),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [_PhoneFormatter()],
                  cursorColor: _p.accent,
                  keyboardAppearance: _p.isDark
                      ? Brightness.dark
                      : Brightness.light,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: _p.text,
                  ),
                  onChanged: (_) {
                    if (_phoneError != null) {
                      setState(() => _phoneError = null);
                    }
                  },
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    labelText: 'Mobile number',
                    labelStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: _p.textMuted,
                    ),
                    floatingLabelStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _p.textMuted,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_phoneError != null)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _phoneError!,
                style: _text(12, weight: FontWeight.w600, color: _p.error),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 1),
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                color: _whatsappGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_rounded,
                size: 11,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(hint, style: _text(12))),
          ],
        ),
        const SizedBox(height: 18),
        _LoginNotice(_notice, error: _noticeIsError),
        Center(
          child: ArrowAction(
            label: 'Send code',
            busy: _busy,
            onPressed: _busy ? null : _send,
          ),
        ),
      ],
    );
  }

  Widget _codeStep(String sentTo) {
    final complete = otpCodeComplete(_code.text);
    final shown = formatOtpPhone(sentTo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: _whatsappGreen.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mark_chat_read_rounded,
              size: 28,
              color: Color(0xFF128C4A),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Enter the code',
          textAlign: TextAlign.center,
          style: _text(20, weight: FontWeight.w800, color: _p.text),
        ),
        const SizedBox(height: 6),
        Text(
          widget.register
              ? 'Code sent on WhatsApp to $shown'
              : 'If $shown has an Eydia account, a code is on its way on '
                    'WhatsApp.',
          textAlign: TextAlign.center,
          style: _text(12.5),
        ),
        const SizedBox(height: 20),
        OtpCodeBoxes(
          controller: _code,
          focusNode: _codeFocus,
          enabled: !_busy,
          hasError: _codeWrong,
          checking: _checking,
          wrongCode: _wrongCode,
          onChanged: _codeChanged,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 20,
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: _checking ? 1 : 0,
              child: Text(
                'Checking…',
                style: _text(12.5, weight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        _LoginNotice(_notice, error: _noticeIsError),
        Center(
          child: ArrowAction(
            label: widget.register
                ? 'Verify & create account'
                : 'Verify & sign in',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: (_busy || !complete) ? null : _verify,
          ),
        ),
        const SizedBox(height: 6),
        // A Wrap, not a Row: with large text the two buttons go on two lines
        // instead of running off the edge.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _busy ? null : _changeNumber,
              icon: const Icon(Icons.edit_rounded, size: 16),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: _link,
              ),
              label: Text(
                'Change number',
                style: _text(12.5, weight: FontWeight.w700, color: _link),
              ),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _paste,
              icon: const Icon(Icons.content_paste_rounded, size: 16),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: _link,
              ),
              label: Text(
                'Paste code',
                style: _text(12.5, weight: FontWeight.w700, color: _link),
              ),
            ),
            TextButton(
              onPressed: (_busy || _cooldown > 0) ? null : _send,
              style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
              child: Text(
                _cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend code',
                style: _text(
                  12.5,
                  weight: FontWeight.w700,
                  color: _cooldown > 0 ? _p.textMuted : _link,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A message under the fields, in the colours of the login page (light or
/// dark). Screen readers announce it when it appears.
class _LoginNotice extends StatelessWidget {
  const _LoginNotice(this.text, {required this.error});

  final String? text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    final message = text;
    final show = message != null && message.isNotEmpty;
    final tone = error ? p.error : p.textMuted;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: !show
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tone.withValues(alpha: 0.30)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      error
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                      size: 18,
                      color: tone,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        message,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
