import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/access_problem.dart';
import '../services/contact_import.dart';
import '../services/share_file.dart';
import '../services/whatsapp_service.dart';
import '../theme/brand.dart';
import '../widgets/gradient_button.dart';
import '../widgets/offline_banner.dart';
import '../widgets/wa_ui.dart';

/// A CSV file the person chose.
class PickedCsv {
  const PickedCsv(this.name, this.text);

  final String name;
  final String text;
}

/// Reads a file of contacts: choose the file, check what was found, import.
/// Pops with a line to show on the Contacts list when something was imported.
class WhatsAppContactImportScreen extends StatefulWidget {
  const WhatsAppContactImportScreen({
    super.key,
    this.pickFile,
    this.importBatch,
    this.shareSample,
  });

  /// Opens the file chooser; replaceable in tests. Null means nothing chosen.
  final Future<PickedCsv?> Function()? pickFile;

  /// Sends one batch; replaceable in tests.
  final Future<ContactImportTotals> Function(List<ContactImportRow> rows)?
  importBatch;

  /// Shares the sample file; replaceable in tests.
  final Future<void> Function(BuildContext buttonContext)? shareSample;

  @override
  State<WhatsAppContactImportScreen> createState() =>
      _WhatsAppContactImportScreenState();
}

enum _Stage { choose, preview, importing, done }

const _maxFileBytes = 5 * 1024 * 1024;

class _WhatsAppContactImportScreenState
    extends State<WhatsAppContactImportScreen> {
  final _code = TextEditingController();
  _Stage _stage = _Stage.choose;
  String _fileName = '';
  ContactImportPlan? _plan;
  String? _problem;

  // Importing: the batches, where we are, and what the server said so far.
  List<List<ContactImportRow>> _batches = [];
  int _next = 0;
  int _doneRows = 0;
  ContactImportTotals _totals = const ContactImportTotals();
  String? _importError;
  bool _running = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<PickedCsv?> _defaultPick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxFileBytes) {
      throw const FormatException('big');
    }
    return PickedCsv(file.name, utf8.decode(bytes, allowMalformed: true));
  }

  Future<void> _choose() async {
    setState(() => _problem = null);
    try {
      final picked = await (widget.pickFile ?? _defaultPick)();
      if (picked == null || !mounted) return;
      final plan = parseContactsCsv(picked.text);
      if (plan.rows.isEmpty) {
        HapticFeedback.mediumImpact();
        setState(() {
          _problem = plan.hadHeader && plan.skippedInvalid > 0
              ? 'No phone numbers were found in "${picked.name}". The file '
                    'needs a phone column and numbers with the country code, '
                    'like 919876543210.'
              : 'No contacts were found in "${picked.name}". Each line needs '
                    'a phone number with the country code, like 919876543210.';
        });
        return;
      }
      setState(() {
        _plan = plan;
        _fileName = picked.name;
        _stage = _Stage.preview;
      });
    } on FormatException {
      setState(
        () => _problem =
            'That file is over 5 MB. Split it and import '
            'the parts one by one.',
      );
    } catch (_) {
      setState(
        () => _problem =
            'Could not open that file. Allow access for Eydia in your phone '
            'settings and try again.',
      );
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    try {
      if (widget.shareSample != null) {
        await widget.shareSample!(buttonContext);
      } else {
        await shareTextFile(
          fileName: sampleContactsFileName,
          content: sampleContactsCsv,
          subject: 'Sample contacts file',
          origin: shareOriginOf(buttonContext),
        );
      }
    } catch (e) {
      if (mounted) showToast(context, errorLine(e));
    }
  }

  /// The people that will be sent: the file's, with the country code put in
  /// front of 10-digit numbers when one was typed.
  List<ContactImportRow> get _rows =>
      withCountryCode(_plan?.rows ?? const [], _code.text);

  Future<void> _start() async {
    if (_running) return;
    _batches = chunkRows(_rows);
    _next = 0;
    _doneRows = 0;
    _totals = const ContactImportTotals();
    _importError = null;
    setState(() => _stage = _Stage.importing);
    await _run();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    setState(() => _importError = null);
    try {
      while (_next < _batches.length) {
        final batch = _batches[_next];
        final t = await (widget.importBatch ?? WhatsAppService.importContacts)(
          batch,
        );
        if (!mounted) return;
        setState(() {
          _totals = _totals + t;
          _doneRows += batch.length;
          _next++;
        });
      }
      if (mounted) setState(() => _stage = _Stage.done);
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _importError = errorLine(e));
    } finally {
      _running = false;
    }
  }

  String get _summary {
    final t = _totals;
    final parts = <String>[
      if (t.created > 0) '${t.created} added',
      if (t.updated > 0) '${t.updated} updated',
      if (t.skipped > 0) '${t.skipped} skipped',
    ];
    return parts.isEmpty ? 'Nothing was changed' : parts.join(', ');
  }

  TextStyle _text(double size, {FontWeight? weight, Color? color}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? muted,
        height: 1.4,
      );

  Widget _card(List<Widget> children) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _chooseStage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _card([
          Text(
            'Import contacts from a CSV file',
            style: _text(16, weight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 8),
          Text(
            'The file needs one person on each line. The columns are '
            'phone, name, email, company and tags. Only the phone is '
            'required, and it must have the country code (like '
            '919876543210). Put several tags in one cell with a | between '
            'them. A first line with the column names is fine.',
            style: _text(13),
          ),
          const SizedBox(height: 8),
          Text(
            'People who are already in your contacts are updated, not added '
            'twice.',
            style: _text(13),
          ),
        ]),
        const SizedBox(height: 16),
        if (_problem != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bad.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(_problem!, style: _text(13, color: bad)),
          ),
          const SizedBox(height: 12),
        ],
        GradientButton(
          label: 'Choose a CSV file',
          icon: Icons.upload_file_rounded,
          onPressed: _choose,
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (ctx) => OutlinedButton.icon(
            onPressed: () => _share(ctx),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Get a sample file'),
          ),
        ),
      ],
    );
  }

  Widget _previewStage() {
    final plan = _plan!;
    final rows = _rows;
    final skippedLines = plan.skippedInvalid;
    final facts = <String>[
      if (skippedLines > 0)
        '$skippedLines ${skippedLines == 1 ? 'line has' : 'lines have'} no '
            'usable number and will be skipped.',
      if (plan.duplicates > 0)
        '${plan.duplicates} repeated '
            '${plan.duplicates == 1 ? 'number is' : 'numbers are'} counted '
            'once.',
      if (plan.emailsDropped > 0)
        '${plan.emailsDropped} '
            '${plan.emailsDropped == 1 ? 'email does' : 'emails do'} not '
            'look right and will be left out.',
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _card([
          Text(_fileName, style: _text(12.5), maxLines: 2),
          const SizedBox(height: 4),
          Text(
            '${rows.length} ${rows.length == 1 ? 'person' : 'people'} ready '
            'to import',
            style: _text(18, weight: FontWeight.w800, color: ink),
          ),
          for (final f in facts) ...[
            const SizedBox(height: 6),
            Text(f, style: _text(12.5)),
          ],
        ]),
        if (plan.withoutCountryCode > 0) ...[
          const SizedBox(height: 12),
          _card([
            Text(
              '${plan.withoutCountryCode} '
              '${plan.withoutCountryCode == 1 ? 'number has' : 'numbers have'} '
              'only 10 digits',
              style: _text(14, weight: FontWeight.w800, color: ink),
            ),
            const SizedBox(height: 4),
            Text(
              'WhatsApp needs the country code in front. Type it below to '
              'add it to those numbers (91 for India), or leave it empty to '
              'import them as they are.',
              style: _text(12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: waInputDecoration(
                'Country code',
                hint: '91',
              ).copyWith(counterText: ''),
            ),
          ]),
        ],
        const SizedBox(height: 12),
        Text('First people in the file', style: _text(12.5)),
        const SizedBox(height: 6),
        for (final r in rows.take(5))
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(12),
            decoration: cardDecoration(),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name.isEmpty ? r.phone : r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _text(14, weight: FontWeight.w700, color: ink),
                      ),
                      if (r.name.isNotEmpty) Text(r.phone, style: _text(12)),
                      if (r.tags.isNotEmpty)
                        Text(
                          r.tags,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _text(12, color: brand),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        GradientButton(
          label:
              'Import ${rows.length} ${rows.length == 1 ? 'contact' : 'contacts'}',
          icon: Icons.check_rounded,
          onPressed: rows.isEmpty ? null : _start,
        ),
        TextButton(
          onPressed: () => setState(() {
            _stage = _Stage.choose;
            _plan = null;
            _code.clear();
          }),
          child: const Text('Choose another file'),
        ),
      ],
    );
  }

  Widget _importingStage() {
    final total = _batches.fold<int>(0, (n, b) => n + b.length);
    final failed = _importError != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        _card([
          Text(
            failed ? 'The import stopped' : 'Importing your contacts',
            style: _text(16, weight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: total == 0 ? null : _doneRows / total,
            minHeight: 6,
            backgroundColor: track,
            color: brand,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
          Text('$_doneRows of $total done', style: _text(13)),
          if (failed) ...[
            const SizedBox(height: 10),
            Text(_importError!, style: _text(13, color: bad)),
            const SizedBox(height: 4),
            Text(
              'What was imported before this is kept. Try again to carry '
              'on from here.',
              style: _text(12.5),
            ),
          ],
        ]),
        if (failed) ...[
          const SizedBox(height: 12),
          GradientButton(
            label: 'Try again',
            icon: Icons.refresh_rounded,
            onPressed: _run,
          ),
          TextButton(
            onPressed: () => Navigator.of(
              context,
            ).pop(_totals.created + _totals.updated > 0 ? _summary : null),
            child: const Text('Close'),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Keep this screen open until it finishes.',
              style: _text(12.5),
            ),
          ),
      ],
    );
  }

  Widget _doneStage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        _card([
          const Icon(Icons.check_circle_rounded, color: good, size: 36),
          const SizedBox(height: 10),
          Text(
            'Import finished',
            style: _text(18, weight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 6),
          Text(_summary, style: _text(14, color: ink)),
        ]),
        const SizedBox(height: 14),
        GradientButton(
          label: 'Done',
          icon: Icons.check_rounded,
          onPressed: () =>
              Navigator.of(context).pop('Import finished: $_summary.'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_stage) {
      _Stage.choose => _chooseStage(),
      _Stage.preview => _previewStage(),
      _Stage.importing => _importingStage(),
      _Stage.done => _doneStage(),
    };
    return PopScope(
      // While a batch is being sent, leaving would hide what is happening.
      canPop: _stage != _Stage.importing || _importError != null,
      child: Scaffold(
        backgroundColor: surface,
        appBar: AppBar(
          title: Text(
            'Import contacts',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          foregroundColor: ink,
        ),
        body: ContentWidth(
          child: Column(
            children: [
              const OfflineBanner(),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
