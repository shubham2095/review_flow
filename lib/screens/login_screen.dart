import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/platform_rules.dart';
import '../services/web_handoff.dart';
import '../theme/brand.dart';
import '../widgets/fade_in.dart';
import '../widgets/otp_sign_in_form.dart';
import '../widgets/password_rules.dart';
import '../widgets/login/login_palette.dart';
import '../widgets/login/login_theme_store.dart';
import '../widgets/login/ring_badge.dart';
import '../widgets/login/round_arrow_button.dart';
import '../widgets/login/soft_segmented.dart';
import '../widgets/login/soft_surface.dart';
import '../widgets/login/step_dots.dart';
import '../widgets/login/theme_toggle.dart';
import '../widgets/sheet_notice.dart';

/// Native login and sign-up. Google login uses the phone's Google account,
/// email login uses /auth/login, and sign-up uses /auth/register.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onLoggedIn});

  final VoidCallback onLoggedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _company = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;

  /// Signing in: a code on WhatsApp (the main way, as on the web) or email
  /// and password.
  bool _otpMode = true;
  bool _busy = false;
  bool _hidePassword = true;

  /// Problems found on the last attempt, by field. A message goes away as soon
  /// as that field is edited.
  Map<String, String> _errors = {};

  /// The dark look of the page, remembered between visits.
  bool _dark = LoginThemeStore.lastKnown ?? false;
  bool _darkChosen = false;

  /// Signed in: the page shows "You're in" for a moment before moving on.
  bool _success = false;

  @override
  void initState() {
    super.initState();
    LoginThemeStore.load().then((saved) {
      // A choice made on this page before the saved one was read wins.
      if (!mounted || _darkChosen || saved == null || saved == _dark) return;
      setState(() => _dark = saved);
    });
    for (final entry in {
      'company': _company,
      'name': _name,
      'email': _email,
      'password': _password,
    }.entries) {
      entry.value.addListener(() {
        if (_errors.containsKey(entry.key)) {
          setState(() => _errors.remove(entry.key));
        }
      });
    }
  }

  void _setDark(bool dark) {
    setState(() {
      _dark = dark;
      _darkChosen = true;
    });
    LoginThemeStore.save(dark);
  }

  /// Signed in. Shows the success state, then (about a second later, so it
  /// can be seen) tells the app, which moves on to the workspace. Nothing is
  /// asked of the server here: the sign-in itself is already done.
  void _succeed() {
    if (_success) return;
    final done = widget.onLoggedIn;
    final wait = loginReducedMotion(context) ? 300 : 1000;
    setState(() => _success = true);
    Future<void>.delayed(Duration(milliseconds: wait), done);
  }

  Future<void> _forgotPassword() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _ForgotPasswordSheet(initialEmail: _email.text.trim()),
    );
  }

  @override
  void dispose() {
    _company.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _succeed();
    } on SignInCancelled {
      // The person closed the Google chooser: nothing to report.
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Every problem the form has right now, by field. [_submit] and the
  /// step-by-step form ([_next]) both use it.
  Map<String, String> _validate() {
    final email = _email.text.trim();
    final password = _password.text;

    final errors = <String, String>{};
    if (email.isEmpty) {
      errors['email'] = 'Enter your email address.';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      errors['email'] = 'Enter a valid email, like name@example.com.';
    }
    if (password.isEmpty) {
      errors['password'] = 'Enter your password.';
    }
    if (_signUp) {
      if (_company.text.trim().isEmpty) {
        errors['company'] = 'Enter your business name.';
      }
      if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name.';
      // Signing in must accept any existing password; only a new one is held
      // to the server's rule.
      final problem = PasswordRules.problem(password);
      if (password.isNotEmpty && problem != null) errors['password'] = problem;
    }
    return errors;
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;

    final errors = _validate();
    if (errors.isNotEmpty) {
      HapticFeedback.mediumImpact();
      setState(() {
        _errors = errors;
        // Show the first field that has a problem.
        final first = _stepKeys.indexWhere(errors.containsKey);
        if (first >= 0 && first != _step) {
          _forward = first > _step;
          _step = first;
        }
      });
      return;
    }

    if (_signUp) {
      await _run(
        () => AuthService.register(
          companyName: _company.text.trim(),
          name: _name.text.trim(),
          email: email,
          password: password,
        ),
      );
    } else {
      await _run(() => AuthService.loginWithEmail(email, password));
    }
  }

  Future<void> _google() async {
    await _run(() async {
      final idToken = await AuthService.googleIdToken();
      await AuthService.loginWithGoogle(idToken);
    });
  }

  String get _title => _signUp ? 'Create your account' : 'Welcome back';

  String get _subtitle {
    if (_signUp) {
      return _otpMode
          ? 'Just your mobile number to get started'
          : 'Start managing your business presence in minutes';
    }
    return _otpMode
        ? 'Sign in with a code sent on WhatsApp'
        : 'Sign in with your email and password';
  }

  // ---- The email form, one field at a time ----

  /// Which field of the email form is on screen (an index into [_stepKeys]).
  int _step = 0;

  /// The last move went forward: the next field slides in from the right.
  bool _forward = true;

  /// The fields of the email form, one per step. Sign-up asks for four.
  List<String> get _stepKeys => _signUp
      ? const ['company', 'name', 'email', 'password']
      : const ['email', 'password'];

  TextEditingController _controllerFor(String key) => switch (key) {
    'company' => _company,
    'name' => _name,
    'email' => _email,
    _ => _password,
  };

  /// Forward: checks the field on screen with the same rules [_submit] uses,
  /// then shows the next one. On the last field it signs in or signs up.
  void _next() {
    if (_busy) return;
    final key = _stepKeys[_step];
    final problem = _validate()[key];
    if (problem != null) {
      HapticFeedback.mediumImpact();
      setState(() => _errors = {key: problem});
      return;
    }
    if (_step >= _stepKeys.length - 1) {
      _submit();
      return;
    }
    setState(() {
      _forward = true;
      _step++;
    });
  }

  void _back() {
    if (_busy || _step == 0) return;
    setState(() {
      _forward = false;
      _step--;
    });
  }

  /// How far the person is: whole steps done, and a bit more once the field
  /// on screen has something in it.
  double _ringProgress() {
    final typed = _controllerFor(_stepKeys[_step]).text.isNotEmpty;
    return ((_step + (typed ? 0.6 : 0)) / _stepKeys.length).clamp(0.0, 1.0);
  }

  Widget _ring() {
    if (_success) return const RingBadge(progress: 1, success: true);
    if (_otpMode) return const RingBadge(progress: 0);
    return ListenableBuilder(
      listenable: _controllerFor(_stepKeys[_step]),
      builder: (context, _) => RingBadge(progress: _ringProgress()),
    );
  }

  Widget _stepField(String key) {
    final last = key == _stepKeys.last;
    final action = last ? TextInputAction.done : TextInputAction.next;
    void submit(String _) => _next();
    switch (key) {
      case 'company':
        return _SoftField(
          controller: _company,
          label: 'Business name',
          icon: Icons.storefront_rounded,
          error: _errors['company'],
          textInputAction: action,
          textCapitalization: TextCapitalization.words,
          autofocus: _step > 0,
          onSubmitted: submit,
        );
      case 'name':
        return _SoftField(
          controller: _name,
          label: 'Full name',
          icon: Icons.person_outline_rounded,
          error: _errors['name'],
          textInputAction: action,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          autofocus: _step > 0,
          onSubmitted: submit,
        );
      case 'email':
        return _SoftField(
          controller: _email,
          label: 'Email address',
          icon: Icons.mail_outline_rounded,
          error: _errors['email'],
          keyboardType: TextInputType.emailAddress,
          textInputAction: action,
          autofillHints: const [AutofillHints.email],
          autofocus: _step > 0,
          onSubmitted: submit,
        );
      default:
        return _SoftField(
          controller: _password,
          label: 'Password',
          icon: Icons.lock_outline_rounded,
          error: _errors['password'],
          obscure: _hidePassword,
          textInputAction: action,
          autofillHints: const [AutofillHints.password],
          autofocus: _step > 0,
          onSubmitted: submit,
          suffix: IconButton(
            tooltip: _hidePassword ? 'Show password' : 'Hide password',
            icon: Icon(
              _hidePassword
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: _palette.textMuted,
              size: 20,
            ),
            onPressed: () => setState(() => _hidePassword = !_hidePassword),
          ),
        );
    }
  }

  /// Under the password: the rule as it is met (new account) or a way back in
  /// when it is forgotten.
  Widget _stepExtras(String key) {
    if (key != 'password') return const SizedBox.shrink();
    if (_signUp) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListenableBuilder(
            listenable: _password,
            builder: (context, _) => Padding(
              padding: const EdgeInsets.only(left: 4, top: 2),
              child: PasswordRulesView(
                password: _password.text,
                pendingColor: _palette.textMuted,
                doneColor: _palette.success,
              ),
            ),
          ),
          if (isIos) ...[const SizedBox(height: 10), const _PlanNote()],
        ],
      );
    }
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _busy ? null : _forgotPassword,
        style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
        child: Text(
          'Forgot password?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _linkColor,
          ),
        ),
      ),
    );
  }

  /// Email and password: one field at a time, sign in or sign up.
  Widget _emailForm() {
    final key = _stepKeys[_step];
    final viewKey = ValueKey('${_signUp ? 'up' : 'in'}-$key');
    final last = _step == _stepKeys.length - 1;
    final label = last ? (_signUp ? 'Create account' : 'Sign in') : 'Continue';
    final switcher = AnimatedSwitcher(
      duration: loginMs(context, 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) {
        final incoming = child.key == viewKey;
        final side = (incoming == _forward) ? 0.3 : -0.3;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(side, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: Column(
        key: viewKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_stepField(key), _stepExtras(key)],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // AnimatedSize cannot run with no duration, so with reduced motion the
        // field simply changes.
        loginReducedMotion(context)
            ? switcher
            : AnimatedSize(
                duration: loginMs(context, 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: switcher,
              ),
        const SizedBox(height: 14),
        Center(
          child: StepDots(count: _stepKeys.length, index: _step),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _step > 0
                    ? TextButton.icon(
                        onPressed: _busy ? null : _back,
                        icon: const Icon(Icons.chevron_left_rounded, size: 20),
                        label: const Text('Back'),
                        style: TextButton.styleFrom(
                          foregroundColor: _palette.textMuted,
                          minimumSize: const Size(48, 48),
                        ),
                      )
                    : null,
              ),
            ),
            RoundArrowButton(
              onPressed: _busy ? null : _next,
              busy: _busy,
              label: label,
            ),
            const Expanded(child: SizedBox()),
          ],
        ),
        Center(
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _palette.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  /// "or", then Google. Google sign-in is Android-only for now
  /// (platform_rules.dart).
  List<Widget> _googleBlock() {
    final p = _palette;
    return [
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(child: Divider(color: p.textMuted.withValues(alpha: 0.3))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'or',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: p.textMuted,
              ),
            ),
          ),
          Expanded(child: Divider(color: p.textMuted.withValues(alpha: 0.3))),
        ],
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: _busy ? null : _google,
        icon: const Icon(Icons.g_mobiledata_rounded, size: 30),
        label: Text(
          'Continue with Google',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: p.text,
          side: BorderSide(color: p.textMuted.withValues(alpha: 0.35)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'New to Eydia? Google creates your account automatically.',
        textAlign: TextAlign.center,
        style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: p.textMuted),
      ),
    ];
  }

  /// Under the form: switch between a code on WhatsApp and email and password.
  Widget _methodSwitch() {
    return Center(
      child: TextButton.icon(
        onPressed: _busy
            ? null
            : () => setState(() {
                _otpMode = !_otpMode;
                _step = 0;
                _forward = true;
              }),
        icon: Icon(
          _otpMode ? Icons.mail_outline_rounded : Icons.sms_outlined,
          size: 18,
        ),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: _linkColor,
        ),
        label: Text(
          _otpMode
              ? 'Use email and password instead'
              : 'Use mobile number instead',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _linkColor,
          ),
        ),
      ),
    );
  }

  Widget _legalLink(String label, String path) {
    return TextButton(
      onPressed: () => openPublicPage(path),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        foregroundColor: _palette.text,
      ),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: _palette.textMuted,
          decoration: TextDecoration.underline,
          decorationColor: _palette.textMuted,
        ),
      ),
    );
  }

  /// The colours of the page.
  LoginPalette get _palette => _dark ? LoginPalette.dark : LoginPalette.light;

  /// Colour of the small text links.
  Color get _linkColor =>
      _palette.isDark ? _palette.accent : _palette.accentDeep;

  @override
  Widget build(BuildContext context) {
    final p = _palette;
    return LoginTheme(
      palette: p,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: p.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: AnimatedContainer(
          duration: loginMs(context, 300),
          color: p.background,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: LoginThemeToggle(
                            dark: _dark,
                            onChanged: _setDark,
                          ),
                        ),
                        FadeIn(
                          child: Column(
                            children: [
                              Container(
                                width: 72,
                                height: 72,
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: p.accent.withValues(alpha: 0.6),
                                    width: 1.2,
                                  ),
                                  boxShadow: raisedShadows(p, depth: 0.5),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Image.asset(
                                    'assets/images/eydia_logo.png',
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'EYDIA',
                                style: GoogleFonts.cinzel(
                                  color: p.accent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 6,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'AUTOMATE · ENGAGE · GROW',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: p.textMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 26),
                        FadeIn(
                          delay: 120,
                          child: SoftSurface(
                            radius: 36,
                            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SoftSegmented(
                                  labels: const ['Sign in', 'Join'],
                                  selected: _signUp ? 1 : 0,
                                  onChanged: (_busy || _success)
                                      ? null
                                      : (i) => setState(() {
                                          _signUp = i == 1;
                                          _step = 0;
                                          _forward = true;
                                        }),
                                ),
                                const SizedBox(height: 22),
                                Center(child: _ring()),
                                const SizedBox(height: 14),
                                AnimatedSwitcher(
                                  duration: loginMs(context, 220),
                                  child: Text(
                                    _success ? "You're in" : _title,
                                    key: ValueKey(_success ? 'in' : _title),
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: p.text,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                AnimatedSwitcher(
                                  duration: loginMs(context, 220),
                                  child: Text(
                                    _success ? 'Signed in securely' : _subtitle,
                                    key: ValueKey(
                                      _success ? 'secure' : _subtitle,
                                    ),
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13.5,
                                      color: p.textMuted,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                if (!_success) ...[
                                  const SizedBox(height: 22),
                                  if (_otpMode) ...[
                                    // The same form signs in and signs up; for a new
                                    // number the server makes the account on verify.
                                    OtpSignInForm(
                                      key: ValueKey(
                                        _signUp ? 'otp-sign-up' : 'otp-sign-in',
                                      ),
                                      register: _signUp,
                                      onSignedIn: _succeed,
                                    ),
                                    if (_signUp && isIos) ...[
                                      const SizedBox(height: 12),
                                      const _PlanNote(),
                                    ],
                                  ] else
                                    _emailForm(),
                                  if (googleSignInAvailable) ..._googleBlock(),
                                  const SizedBox(height: 4),
                                  _methodSwitch(),
                                ] else
                                  const SizedBox(height: 20),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        FadeIn(
                          delay: 260,
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.lock_rounded,
                                    size: 13,
                                    color: p.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Secure sign-in for your Eydia account',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'By continuing you agree to our',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      color: p.textMuted,
                                    ),
                                  ),
                                  _legalLink('Terms', '/terms-and-conditions'),
                                  Text(
                                    'and',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      color: p.textMuted,
                                    ),
                                  ),
                                  _legalLink(
                                    'Privacy Policy',
                                    '/privacy-policy',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One field of the email form: a sunk-in soft field with an icon, a floating
/// label, and its problem (if any) written under it.
class _SoftField extends StatelessWidget {
  const _SoftField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.onSubmitted,
    this.error,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.autofocus = false,
    this.suffix,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final ValueChanged<String> onSubmitted;
  final String? error;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final p = LoginTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftSurface(
          inset: true,
          radius: 22,
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              Icon(icon, size: 20, color: p.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscure,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  textCapitalization: textCapitalization,
                  autofillHints: autofillHints,
                  autofocus: autofocus,
                  cursorColor: p.accent,
                  keyboardAppearance: p.isDark
                      ? Brightness.dark
                      : Brightness.light,
                  onSubmitted: onSubmitted,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    labelText: label,
                    labelStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: p.textMuted,
                    ),
                    floatingLabelStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.textMuted,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                ),
              ),
              ?suffix,
            ],
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.error,
                  height: 1.3,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// iOS: a new account still needs an active plan, said up front instead of
/// ending on a locked screen.
class _PlanNote extends StatelessWidget {
  const _PlanNote();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Eydia is a service for businesses. A new account '
      'opens the workspace once a plan is active on it.',
      textAlign: TextAlign.center,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 11.5,
        height: 1.4,
        color: LoginTheme.of(context).textMuted,
      ),
    );
  }
}

/// Asks for the account email and has the server send a reset link. The link
/// opens a page on the web where the new password is chosen.
class _ForgotPasswordSheet extends StatefulWidget {
  const _ForgotPasswordSheet({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  bool _sent = false;
  String? _emailError;
  String? _notice;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  /// The server allows only a few requests a minute: ask the person to wait
  /// rather than let them hit that wall.
  void _startCooldown() {
    _cooldown = 45;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _cooldown = _cooldown > 0 ? _cooldown - 1 : 0);
      if (_cooldown == 0) t.cancel();
    });
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      HapticFeedback.mediumImpact();
      setState(() => _emailError = 'Enter the email you signed up with.');
      return;
    }
    setState(() {
      _busy = true;
      _emailError = null;
      _notice = null;
    });
    try {
      await AuthService.forgotPassword(email);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
      });
      _startCooldown();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _notice = friendlyException(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _sent ? 'Check your email' : 'Reset your password',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _sent
                  ? 'If ${_email.text.trim()} has an Eydia account, we have sent a link to reset the password. Open it, choose a new password, then come back and sign in. It can take a minute to arrive, and may be in spam.'
                  : "Enter your account email and we'll send you a link to choose a new password.",
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                height: 1.45,
                color: muted,
              ),
            ),
            const SizedBox(height: 16),
            if (!_sent) ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
                onSubmitted: (_) => _busy ? null : _send(),
                decoration: InputDecoration(
                  labelText: 'Email address',
                  errorText: _emailError,
                  filled: true,
                  fillColor: surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            SheetNotice(_notice),
            FilledButton(
              onPressed: (_busy || _cooldown > 0) ? null : _send,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _cooldown > 0
                          ? 'Send again in ${_cooldown}s'
                          : (_sent ? 'Send the link again' : 'Send reset link'),
                    ),
            ),
            if (_sent)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to sign in'),
              ),
          ],
        ),
      ),
    );
  }
}
