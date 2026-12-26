import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/account_models.dart';
import '../services/account_service.dart';
import '../services/api_service.dart';
import '../services/location_store.dart';
import '../services/qr_share.dart';
import '../theme/brand.dart';
import '../widgets/date_format.dart';
import '../widgets/brand_kit_card.dart';
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_view.dart';

const _tones = [
  'Friendly',
  'Professional',
  'Warm and personal',
  'Short and polite',
];

/// What a reply sounds like in each tone, so the choice is not a guess.
const _toneExamples = {
  'Friendly':
      'Thanks so much for the kind words! We loved having you and hope to see you again soon.',
  'Professional':
      'Thank you for your feedback. We appreciate your time and look forward to serving you again.',
  'Warm and personal':
      'Your review truly made our day. It means the world to our whole team, thank you!',
  'Short and polite': 'Thank you for your review. We hope to see you again.',
};

/// How many of the four automations are switched on.
int automationsOn(AutomationSettings s) => [
  s.autoReviewReplies,
  s.autoPosts,
  s.autoPhotos,
  s.qrReviewAssist,
].where((v) => v).length;

/// "Run now" works on replies, posts and photos, and needs a location. The QR
/// page alone has nothing to run.
bool canRunNow(AutomationSettings s, bool hasLocation) =>
    hasLocation && (s.autoReviewReplies || s.autoPosts || s.autoPhotos);

/// ON/OFF switches for the AI features, the posting rhythm and the QR page that
/// helps customers write a review.
class AutomationScreen extends StatefulWidget {
  const AutomationScreen({
    super.key,
    this.load,
    this.save,
    this.runNow,
    this.pickLogo,
    this.uploadLogo,
  });

  /// Replace the server calls and the photo picker (tests). Each one gets the
  /// location being looked at, or null for the main one.
  final Future<AutomationData> Function(String? locationId)? load;
  final Future<AutomationData> Function(
    Map<String, dynamic> body,
    String? locationId,
  )?
  save;
  final Future<AutomationRun> Function(String? locationId)? runNow;
  final Future<PickedLogo?> Function()? pickLogo;
  final Future<({String url, String path})> Function(PickedLogo logo)?
  uploadLogo;

  @override
  State<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends State<AutomationScreen> {
  AutomationData? _data;
  bool _loading = true;
  String? _error;
  double _perWeek = 2;
  double _queue = 4;
  bool _running = false;

  /// Settings being saved, by key. Each switch locks only itself while it saves.
  final Set<String> _busyKeys = {};

  /// What the person just chose, shown at once while the server confirms.
  final Map<String, dynamic> _local = {};

  String? get _location => LocationStore.selectedId.value;

  /// Counts the loads. When the location changes while a load is still on its
  /// way, the old answer (for the other location) arrives late and is ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    LocationStore.selectedId.addListener(_onLocationChanged);
    _load();
  }

  @override
  void dispose() {
    LocationStore.selectedId.removeListener(_onLocationChanged);
    super.dispose();
  }

  /// Every location keeps its own switches and brand kit, so a different
  /// location means different settings.
  void _onLocationChanged() {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _local.clear();
      // The other location's settings and brand kit must not stay on screen
      // (the brand form would keep them and Save would write them here).
      _data = null;
      _error = null;
    });
    _load();
  }

  void _apply(AutomationData data) {
    _data = data;
    _perWeek = data.settings.postsPerWeek.toDouble();
    _queue = data.settings.postQueueTarget.toDouble();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final data = await (widget.load ?? _serverLoad)(_location);
      if (!mounted || generation != _generation) return;
      setState(() {
        _apply(data);
        _error = null;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = friendlyException(e).message);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  static Future<AutomationData> _serverLoad(String? loc) =>
      AccountService.automation(locationId: loc);

  static Future<AutomationData> _serverSave(
    Map<String, dynamic> body,
    String? loc,
  ) => AccountService.updateAutomation(body, locationId: loc);

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(milliseconds: 2200),
        ),
      );
  }

  bool _flag(String key, bool server) => (_local[key] as bool?) ?? server;

  /// Saves one setting. The control moves at once; if the server says no it
  /// goes back and the reason is shown.
  Future<void> _save(String key, dynamic value, {String? done}) async {
    if (_busyKeys.contains(key)) return;
    final location = _location;
    setState(() {
      _local[key] = value;
      _busyKeys.add(key);
    });
    try {
      final data = await (widget.save ?? _serverSave)({key: value}, location);
      // Saved for another location than the one on screen now: not shown.
      if (!mounted || location != _location) return;
      setState(() {
        _local.remove(key);
        _apply(data);
      });
      HapticFeedback.selectionClick();
      if (done != null) _message(done);
    } catch (e) {
      if (!mounted || location != _location) return;
      setState(() => _local.remove(key));
      _message(friendlyException(e).message);
      // The sliders hold their own value: put them back to what the server has.
      final d = _data;
      if (d != null) {
        setState(() {
          _perWeek = d.settings.postsPerWeek.toDouble();
          _queue = d.settings.postQueueTarget.toDouble();
        });
      }
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }

  /// Saves the brand kit fields. True when the server kept them.
  Future<bool> _saveBrand(Map<String, String> fields) async {
    final location = _location;
    try {
      final data = await (widget.save ?? _serverSave)({
        'brand': fields,
      }, location);
      if (!mounted || location != _location) return false;
      setState(() => _apply(data));
      return true;
    } catch (e) {
      if (mounted && location == _location) {
        _message(friendlyException(e).message);
      }
      return false;
    }
  }

  /// Runs what is switched on right now, instead of waiting for the server's
  /// hourly run. Replies are published, so it asks first.
  Future<void> _runNow() async {
    if (_running) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Run automation now?'),
        content: const Text(
          'The AI works through everything that is switched on: it replies to '
          'new reviews, and schedules posts and photos. Replies are public. '
          'It can take up to a minute.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Run now'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _running = true);
    try {
      final run = await (widget.runNow ?? _serverRun)(_location);
      if (!mounted) return;
      setState(() => _apply(run.data));
      HapticFeedback.mediumImpact();
      _message(run.message);
    } catch (e) {
      if (mounted) _message(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  static Future<AutomationRun> _serverRun(String? loc) =>
      AccountService.runAutomationNow(locationId: loc);

  /// A tone that is not in the list, written by the person.
  Future<void> _ownTone() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Write your own tone'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'warm, friendly and professional',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Use this tone'),
          ),
        ],
      ),
    );
    // The dialog is still fading out, so the controller is left to the GC.
    if (text == null || text.isEmpty || !mounted) return;
    await _save('reply_tone', text, done: 'Reply tone: $text');
  }

  /// Turning on anything that publishes to Google by itself deserves a second look.
  Future<void> _toggle({
    required String key,
    required bool on,
    required String onMessage,
    required String offMessage,
    String? confirmTitle,
    String? confirmText,
  }) async {
    if (on && confirmTitle != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(confirmTitle),
          content: Text(confirmText ?? ''),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Turn on'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _save(key, on, done: on ? onMessage : offMessage);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    return Scaffold(
      backgroundColor: surface,
      body: _loading && data == null
          ? const SkeletonList(count: 4, itemHeight: 110, headerHeight: 130)
          : _error != null && data == null
          ? Center(
              child: StateView.error(
                title: 'Could not load automation',
                text: _error!,
                onRetry: _load,
              ),
            )
          : RefreshIndicator(
              color: brand,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [if (data != null) ..._content(data)],
              ),
            ),
    );
  }

  List<Widget> _content(AutomationData data) {
    final s = data.settings;
    final tone = (_local['reply_tone'] as String?) ?? s.replyTone;
    final example = _toneExamples[tone];

    return [
      FadeIn(
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [royalIndigo, royalViolet]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: royalGold, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.business.isEmpty
                              ? 'Your business'
                              : data.business,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${automationsOn(s)} of 4 automations on',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          s.lastRunAt == null
                              ? 'Automation has not run yet'
                              : 'Last run ${fmtDateTime(s.lastRunAt!)}',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (canRunNow(s, data.hasLocation)) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _running ? null : _runNow,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: royalIndigo,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    icon: _running
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(_running ? 'Running...' : 'Run now'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (!data.hasLocation)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: warn.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: warn.withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: warn),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Connect Google and import a location first. Automation works on your main location.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    height: 1.35,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 14),
      _SwitchCard(
        icon: Icons.reply_rounded,
        title: 'Auto-reply to reviews',
        text: 'The AI writes and posts a reply to new Google reviews.',
        value: _flag('auto_review_replies', s.autoReviewReplies),
        busy: _busyKeys.contains('auto_review_replies'),
        onChanged: (v) => _toggle(
          key: 'auto_review_replies',
          on: v,
          onMessage: 'Auto-reply is on',
          offMessage: 'Auto-reply is off',
          confirmTitle: 'Reply to reviews automatically?',
          confirmText:
              'The AI will write and post replies to new reviews on your Google profile by itself, in the "${tone.isEmpty ? 'Friendly' : tone}" tone. Replies are public. You can turn this off any time.',
        ),
      ),
      _SwitchCard(
        icon: Icons.article_rounded,
        title: 'Auto Google posts',
        text: 'Keeps a queue of AI posts and publishes them on schedule.',
        value: _flag('auto_posts', s.autoPosts),
        busy: _busyKeys.contains('auto_posts'),
        onChanged: (v) => _toggle(
          key: 'auto_posts',
          on: v,
          onMessage: 'Auto posts are on',
          offMessage: 'Auto posts are off',
          confirmTitle: 'Publish posts automatically?',
          confirmText:
              'The AI will create posts and publish them on your Google profile on the schedule below. You can turn this off any time.',
        ),
      ),
      _SwitchCard(
        icon: Icons.photo_library_rounded,
        title: 'Auto photos',
        text: 'Publishes your saved photos on schedule.',
        value: _flag('auto_photos', s.autoPhotos),
        busy: _busyKeys.contains('auto_photos'),
        onChanged: (v) => _toggle(
          key: 'auto_photos',
          on: v,
          onMessage: 'Auto photos are on',
          offMessage: 'Auto photos are off',
          confirmTitle: 'Publish photos automatically?',
          confirmText:
              'Your saved photos will be published to your Google profile on schedule. You can turn this off any time.',
        ),
      ),
      _SwitchCard(
        icon: Icons.qr_code_2_rounded,
        title: 'QR review assist',
        text:
            'Customers scan a QR code and AI helps them write a Google review.',
        value: _flag('qr_review_assist', s.qrReviewAssist),
        busy: _busyKeys.contains('qr_review_assist'),
        onChanged: (v) => _toggle(
          key: 'qr_review_assist',
          on: v,
          onMessage: 'QR review assist is on',
          offMessage: 'QR review assist is off',
        ),
      ),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reply tone',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in {
                  ..._tones,
                  if (s.replyTone.isNotEmpty) s.replyTone,
                })
                  ChoiceChip(
                    label: Text(t),
                    selected: tone == t,
                    showCheckmark: false,
                    onSelected: _busyKeys.contains('reply_tone')
                        ? null
                        : (_) => _save('reply_tone', t, done: 'Reply tone: $t'),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('Write your own'),
                  onPressed: _busyKeys.contains('reply_tone') ? null : _ownTone,
                ),
              ],
            ),
            if (example != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Example reply',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      example,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        height: 1.4,
                        fontStyle: FontStyle.italic,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Make ${_perWeek.round()} ${_perWeek.round() == 1 ? 'post' : 'posts'} a week',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Slider(
              value: _perWeek,
              min: 1,
              max: 14,
              divisions: 13,
              label: '${_perWeek.round()}',
              onChanged: _busyKeys.contains('posts_per_week')
                  ? null
                  : (v) => setState(() => _perWeek = v),
              onChangeEnd: (v) => _save('posts_per_week', v.round()),
            ),
            Text(
              'Keep ${_queue.round()} ${_queue.round() == 1 ? 'post' : 'posts'} ready in the queue',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Slider(
              value: _queue,
              min: 1,
              max: 12,
              divisions: 11,
              label: '${_queue.round()}',
              onChanged: _busyKeys.contains('post_queue_target')
                  ? null
                  : (v) => setState(() => _queue = v),
              onChangeEnd: (v) => _save('post_queue_target', v.round()),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      BrandKitCard(
        // A new location brings a fresh form. (A save or a new logo must not:
        // the form the person is typing in would be thrown away.)
        key: ValueKey(_location ?? 'main'),
        brand: data.brand,
        onSave: _saveBrand,
        pickLogo: widget.pickLogo,
        uploadLogo: widget.uploadLogo,
      ),
      const SizedBox(height: 14),
      _QrCard(data: data, onMessage: _message),
    ];
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String text;
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: cardDecoration(),
      // The card paints a white background; this carries the tile's ripple.
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          value: value,
          onChanged: busy ? null : onChanged,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          secondary: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: (value ? brand : muted).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: value ? brand : muted, size: 20),
          ),
          title: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: ink,
            ),
          ),
          subtitle: Text(
            text,
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
          ),
        ),
      ),
    );
  }
}

class _QrCard extends StatefulWidget {
  const _QrCard({required this.data, required this.onMessage});

  final AutomationData data;
  final ValueChanged<String> onMessage;

  @override
  State<_QrCard> createState() => _QrCardState();
}

class _QrCardState extends State<_QrCard> {
  bool _preparing = false;

  /// A print-ready picture: black code on white with a quiet margin, big enough
  /// to print on a counter card.
  Future<void> _shareImage(String url) async {
    if (_preparing) return;
    setState(() => _preparing = true);
    try {
      await shareQrImage(url);
    } catch (_) {
      widget.onMessage('Could not prepare the QR image. Please try again.');
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final url = data.assistUrlPreview;
    final active = data.assistUrl.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Review QR code',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          if (url.isEmpty)
            Text(
              'Add your Google review link first (Business profile), then your QR code appears here.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: muted),
            )
          else ...[
            Text(
              active
                  ? 'Print this on your counter or bill. Customers scan it to leave a review.'
                  : 'Preview only. Turn on QR review assist above to activate this page.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: muted),
            ),
            const SizedBox(height: 14),
            Center(
              child: Semantics(
                label: 'QR code that opens your review page',
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE6EAF2)),
                  ),
                  child: QrImageView(data: url, size: 180),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              url,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(fontSize: 11, color: muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: url));
                      HapticFeedback.selectionClick();
                      widget.onMessage('Link copied');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy link'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => SharePlus.instance.share(
                      ShareParams(text: 'Leave us a Google review: $url'),
                    ),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share link'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _preparing ? null : () => _shareImage(url),
              icon: _preparing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.image_rounded, size: 18),
              label: Text(
                _preparing ? 'Preparing...' : 'Share QR as image to print',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
