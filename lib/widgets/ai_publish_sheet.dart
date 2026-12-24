import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/ai_media_models.dart';
import '../models/gbp_models.dart';
import '../services/access_problem.dart';
import '../services/ai_publish_log.dart';
import '../services/gbp_service.dart';
import '../services/location_store.dart';
import '../theme/brand.dart';
import 'confirm_publish.dart';
import 'date_format.dart';
import 'gradient_button.dart';
import 'wa_ui.dart';

/// What happened when an image was sent to Google.
class AiPublishOutcome {
  const AiPublishOutcome({required this.action, required this.message});

  /// `post`, `photo`, `schedule`, or `draft` when it was saved but Google did
  /// not take it yet.
  final String action;
  final String message;
}

/// Post captions go up to 1500 on the server; the web stops at 1490.
const kPostCaptionMax = 1490;

/// A photo caption is 255 on the server (the web page lets more through and
/// then fails).
const kPhotoCaptionMax = 255;

/// What is wrong with the choices, or null.
String? aiPublishProblem({
  required bool isPost,
  required String caption,
  required DateTime? scheduleAt,
  required String? locationId,
  DateTime? now,
}) {
  final text = caption.trim();
  if (locationId == null || locationId.isEmpty) {
    return 'Connect a Google Business Profile location first.';
  }
  if (isPost && text.isEmpty) return 'Add a caption for your post.';
  if (isPost && text.length > kPostCaptionMax) {
    return 'Shorten the caption to $kPostCaptionMax characters (now ${text.length}).';
  }
  if (!isPost && text.length > kPhotoCaptionMax) {
    return 'A photo caption can be $kPhotoCaptionMax characters (now ${text.length}).';
  }
  if (scheduleAt != null && !scheduleAt.isAfter(now ?? DateTime.now())) {
    return 'Pick a time in the future.';
  }
  return null;
}

/// Send an AI image to the Google Business Profile as a post or a photo, now
/// or at a chosen time. Pops with an [AiPublishOutcome].
class AiPublishSheet extends StatefulWidget {
  const AiPublishSheet({
    super.key,
    required this.media,
    this.suggestedCaption = '',
    this.alreadyDone = const {},
    this.locations,
    this.initialLocationId,
    this.createPost,
    this.createPhoto,
    this.publishPost,
    this.publishPhoto,
  });

  final AiMedia media;

  /// The caption the AI suggested, used instead of the image description.
  final String suggestedCaption;

  /// What was already done with this image on this phone.
  final Set<String> alreadyDone;
  final List<GbpLocation>? locations;
  final String? initialLocationId;

  /// Server calls, replaceable in tests. Create gives back the new id.
  final Future<String> Function(Map<String, dynamic> body)? createPost;
  final Future<String> Function(Map<String, dynamic> body)? createPhoto;
  final Future<void> Function(String id)? publishPost;
  final Future<void> Function(String id)? publishPhoto;

  @override
  State<AiPublishSheet> createState() => _AiPublishSheetState();
}

class _AiPublishSheetState extends State<AiPublishSheet> {
  bool _isPost = true;
  bool _saving = false;
  String? _problem;
  DateTime? _scheduleAt;
  late String? _locationId;
  late final _caption = TextEditingController(
    text: widget.suggestedCaption.trim().isNotEmpty
        ? widget.suggestedCaption.trim()
        : widget.media.prompt.trim(),
  );

  List<GbpLocation> get _locations =>
      widget.locations ?? LocationStore.locations.value;

  @override
  void initState() {
    super.initState();
    final picked = widget.initialLocationId ?? LocationStore.selectedId.value;
    _locationId = _locations.any((l) => l.id == picked)
        ? picked
        : (_locations.isNotEmpty ? _locations.first.id : null);
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final initial = _scheduleAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduleAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _problem = null;
    });
  }

  String? get _place {
    for (final l in _locations) {
      if (l.id == _locationId) return l.name;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving) return;
    final problem = aiPublishProblem(
      isPost: _isPost,
      caption: _caption.text,
      scheduleAt: _scheduleAt,
      locationId: _locationId,
    );
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    final scheduled = _scheduleAt;
    if (scheduled == null &&
        !await confirmPublish(
          context,
          what: _isPost ? 'post' : 'photo',
          where: _place,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      final text = _caption.text.trim();
      final body = <String, dynamic>{
        'location': _locationId,
        'image_url': widget.media.imageData,
        if (scheduled != null)
          'schedule_at': scheduled.toUtc().toIso8601String(),
        if (_isPost) ...{'summary': text, 'type': 'STANDARD'},
        if (!_isPost) 'caption': text.isEmpty ? null : text,
      };
      final id = _isPost
          ? await (widget.createPost ?? _createPost)(body)
          : await (widget.createPhoto ?? _createPhoto)(body);
      final what = _isPost ? 'Post' : 'Photo';
      AiPublishOutcome outcome;
      if (scheduled != null) {
        outcome = AiPublishOutcome(
          action: AiPublishLog.schedule,
          message: '$what scheduled for ${fmtDateTime(scheduled)}.',
        );
      } else {
        try {
          await (_isPost
              ? (widget.publishPost ?? _publishPost)
              : (widget.publishPhoto ?? _publishPhoto))(id);
          outcome = AiPublishOutcome(
            action: _isPost ? AiPublishLog.post : AiPublishLog.photo,
            message: _isPost
                ? 'Posted to your Google Business Profile.'
                : 'Photo added to your Google Business Profile.',
          );
        } catch (e) {
          // It exists on the server as a draft: say where, and why Google said no.
          outcome = AiPublishOutcome(
            action: 'draft',
            message:
                'Saved in Posts and Photos, but Google did not take it yet: ${errorLine(e)} Open it there and publish again.',
          );
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(outcome);
    } catch (e) {
      if (mounted) setState(() => _problem = errorLine(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static Future<String> _createPost(Map<String, dynamic> body) async =>
      (await GbpService.createPost(body)).id;
  static Future<String> _createPhoto(Map<String, dynamic> body) async =>
      (await GbpService.createPhoto(body)).id;
  static Future<void> _publishPost(String id) async {
    await GbpService.publishPost(id);
  }

  static Future<void> _publishPhoto(String id) async {
    await GbpService.publishPhoto(id);
  }

  String get _buttonLabel {
    if (_scheduleAt != null) {
      return _isPost ? 'Schedule post' : 'Schedule photo';
    }
    return _isPost ? 'Post now' : 'Add photo now';
  }

  @override
  Widget build(BuildContext context) {
    final bytes = aiMediaBytes(widget.media.imageData);
    final done = widget.alreadyDone;
    final repeat =
        (_isPost && done.contains(AiPublishLog.post)) ||
        (!_isPost && done.contains(AiPublishLog.photo));
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: muted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Add to Google Business Profile',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: ink,
              ),
            ),
            const SizedBox(height: 12),
            if (bytes != null)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytes,
                    height: 150,
                    fit: BoxFit.cover,
                    cacheHeight: 450,
                    semanticLabel: widget.media.prompt,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.campaign_rounded),
                  label: Text('Post'),
                ),
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.photo_library_rounded),
                  label: Text('Photo'),
                ),
              ],
              selected: {_isPost},
              onSelectionChanged: _saving
                  ? null
                  : (s) => setState(() {
                      _isPost = s.first;
                      _problem = null;
                    }),
            ),
            const SizedBox(height: 6),
            Text(
              _isPost
                  ? 'A post shows in "Updates" on your profile.'
                  : 'A photo goes into your photo gallery.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
            ),
            if (repeat)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _isPost
                      ? 'You already posted this image.'
                      : 'You already added this image to your photos.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: warn,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (_locations.length > 1) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _locationId,
                isExpanded: true,
                decoration: waInputDecoration('Location', onWhite: false),
                items: [
                  for (final l in _locations)
                    DropdownMenuItem(
                      value: l.id,
                      child: Text(l.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _locationId = v),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _caption,
              enabled: !_saving,
              minLines: 3,
              maxLines: 6,
              maxLength: _isPost ? kPostCaptionMax : kPhotoCaptionMax,
              textCapitalization: TextCapitalization.sentences,
              decoration: waInputDecoration(
                _isPost ? 'Caption' : 'Caption (optional)',
                hint: _isPost
                    ? 'Write a caption for your Google post'
                    : 'Optional caption for this photo',
                onWhite: false,
              ),
              onChanged: (_) {
                if (_problem != null) setState(() => _problem = null);
              },
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickTime,
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: Text(
                      _scheduleAt == null
                          ? 'Schedule for later (optional)'
                          : fmtDateTime(_scheduleAt!),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_scheduleAt != null)
                  IconButton(
                    tooltip: 'Post now instead',
                    onPressed: _saving
                        ? null
                        : () => setState(() => _scheduleAt = null),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _problem!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      color: bad,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            GradientButton(
              label: _buttonLabel,
              busy: _saving,
              onPressed: _submit,
              icon: _scheduleAt != null
                  ? Icons.schedule_send_rounded
                  : Icons.send_rounded,
            ),
          ],
        ),
      ),
    );
  }
}
