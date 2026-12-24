import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/skeleton.dart';

/// Contact details and ratings the public website shows in its footer and on
/// the home page. Changes go live at once.
class AdminSiteTab extends StatefulWidget {
  const AdminSiteTab({
    super.key,
    this.load = AdminService.siteSettings,
    this.save = AdminService.saveSiteSettings,
  });

  final Future<SiteSettings> Function() load;
  final Future<SiteSettings> Function(SiteSettings) save;

  @override
  State<AdminSiteTab> createState() => _AdminSiteTabState();
}

class _AdminSiteTabState extends State<AdminSiteTab> {
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _address = TextEditingController();
  final _facebook = TextEditingController();
  final _instagram = TextEditingController();
  final _youtube = TextEditingController();
  final _linkedin = TextEditingController();
  final Map<String, TextEditingController> _scores = {};
  final Map<String, TextEditingController> _counts = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  /// Problems shown under a field, by field name.
  final Map<String, String> _problems = {};

  List<TextEditingController> get _all => [
    _email,
    _phone,
    _whatsapp,
    _address,
    _facebook,
    _instagram,
    _youtube,
    _linkedin,
    ..._scores.values,
    ..._counts.values,
  ];

  @override
  void initState() {
    super.initState();
    for (final p in kSiteRatingPlatforms) {
      _scores[p.$1] = TextEditingController();
      _counts[p.$1] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(SiteSettings s) {
    _email.text = s.email;
    _phone.text = s.phone;
    _whatsapp.text = s.whatsapp;
    _address.text = s.address;
    _facebook.text = s.facebook;
    _instagram.text = s.instagram;
    _youtube.text = s.youtube;
    _linkedin.text = s.linkedin;
    for (final p in kSiteRatingPlatforms) {
      final r = s.ratings[p.$1] ?? kDefaultSiteRatings[p.$1]!;
      _scores[p.$1]!.text = r.score;
      _counts[p.$1]!.text = r.count;
    }
  }

  Future<void> _load() async {
    try {
      final s = await widget.load();
      if (!mounted) return;
      setState(() {
        _fill(s);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// What is wrong with the form, by field. Empty when it can be saved.
  Map<String, String> _check() {
    final p = <String, String>{};
    final email = _email.text.trim();
    if (email.isNotEmpty && !_emailPattern.hasMatch(email)) {
      p['email'] = 'Enter a valid email address.';
    }
    for (final e in {
      'facebook': _facebook,
      'instagram': _instagram,
      'youtube': _youtube,
      'linkedin': _linkedin,
    }.entries) {
      final v = e.value.text.trim();
      if (v.isNotEmpty && !RegExp(r'^https?://\S+$').hasMatch(v)) {
        p[e.key] = 'Start with http:// or https://';
      }
    }
    for (final pl in kSiteRatingPlatforms) {
      final v = _scores[pl.$1]!.text.trim();
      final n = double.tryParse(v);
      if (v.isNotEmpty && (n == null || n < 0 || n > 5)) {
        p['score_${pl.$1}'] = 'A number from 0 to 5.';
      }
    }
    return p;
  }

  Future<void> _save() async {
    final problems = _check();
    setState(() {
      _problems
        ..clear()
        ..addAll(problems);
    });
    if (problems.isNotEmpty) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.save(
        SiteSettings(
          email: _email.text,
          phone: _phone.text,
          whatsapp: _whatsapp.text,
          address: _address.text,
          facebook: _facebook.text,
          instagram: _instagram.text,
          youtube: _youtube.text,
          linkedin: _linkedin.text,
          ratings: {
            for (final p in kSiteRatingPlatforms)
              p.$1: SiteRating(_scores[p.$1]!.text, _counts[p.$1]!.text),
          },
        ),
      );
      if (!mounted) return;
      setState(() => _fill(saved));
      _message('Website details saved. They show on the site right away.');
    } catch (e) {
      _message(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    TextInputType? type,
    int lines = 1,
    String? problem,
    List<TextInputFormatter>? formatters,
    int? maxLength,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: type,
        maxLines: lines,
        maxLength: maxLength,
        inputFormatters: formatters,
        decoration: adminInput(
          label,
          hint: hint,
        ).copyWith(errorText: problem, counterText: ''),
      ),
    );
  }

  Widget _heading(String text, String sub) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          sub,
          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SkeletonList(count: 3, itemHeight: 120, headerHeight: 90);
    }
    if (_error != null) {
      return SingleChildScrollView(
        child: AdminMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load website details',
          text: _error!,
          onRetry: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(
                'Website footer and contact',
                'These show in the footer of the public website. Changes go live at once.',
              ),
              _field(
                _email,
                'Email',
                hint: 'hello@eydia.in',
                type: TextInputType.emailAddress,
                problem: _problems['email'],
              ),
              _field(
                _phone,
                'Phone',
                hint: '+91 93119 15615',
                type: TextInputType.phone,
              ),
              _field(
                _whatsapp,
                'WhatsApp number',
                hint: '919311915615',
                type: TextInputType.number,
                formatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12, left: 4),
                child: Text(
                  'Digits only, country code first.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: muted,
                  ),
                ),
              ),
              _field(
                _address,
                'Address',
                hint: 'Nehru Place, New Delhi, 110019, India',
                type: TextInputType.multiline,
                lines: 3,
              ),
              _field(
                _facebook,
                'Facebook link',
                hint: 'https://facebook.com/eydia.ai',
                type: TextInputType.url,
                problem: _problems['facebook'],
              ),
              _field(
                _instagram,
                'Instagram link',
                hint: 'https://instagram.com/eydia.ai',
                type: TextInputType.url,
                problem: _problems['instagram'],
              ),
              _field(
                _youtube,
                'YouTube link (optional)',
                type: TextInputType.url,
                problem: _problems['youtube'],
              ),
              _field(
                _linkedin,
                'LinkedIn link (optional)',
                type: TextInputType.url,
                problem: _problems['linkedin'],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(
                'Home page ratings',
                'The rating cards in the "Trusted by" part of the home page.',
              ),
              for (final p in kSiteRatingPlatforms) ...[
                Text(
                  p.$2,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: _field(
                        _scores[p.$1]!,
                        'Score',
                        hint: '4.8',
                        type: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        problem: _problems['score_${p.$1}'],
                        maxLength: 8,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        _counts[p.$1]!,
                        'Count',
                        hint: '247 ratings',
                        maxLength: 40,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save website details'),
        ),
      ],
    );
  }
}
