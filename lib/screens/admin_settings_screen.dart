import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/skeleton.dart';
import 'admin_site_tab.dart';

/// What the settings screen asks the server to do. Tests give their own.
class SettingsActions {
  const SettingsActions({
    this.invoiceLoad = AdminService.invoiceSettings,
    this.invoiceSave = AdminService.saveInvoiceSettings,
    this.aiLoad = AdminService.aiSettings,
    this.aiSave = AdminService.saveAiSettings,
    this.aiTest = AdminService.testAiProvider,
    this.aiTestImage = AdminService.testAiImage,
  });

  final Future<InvoiceSettings> Function() invoiceLoad;
  final Future<InvoiceSettings> Function(Map<String, dynamic>) invoiceSave;
  final Future<AiSettingsData> Function() aiLoad;
  final Future<AiSettingsData> Function(Map<String, dynamic>) aiSave;
  final Future<AiTestResult> Function(String provider) aiTest;
  final Future<AiTestResult> Function(String provider) aiTestImage;
}

/// Platform settings: seller details printed on invoices, the website's
/// contact details and ratings, and the AI provider.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({
    super.key,
    this.actions = const SettingsActions(),
    this.siteLoad = AdminService.siteSettings,
    this.siteSave = AdminService.saveSiteSettings,
  });

  final SettingsActions actions;
  final Future<SiteSettings> Function() siteLoad;
  final Future<SiteSettings> Function(SiteSettings) siteSave;

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                for (final (i, label, icon) in const [
                  (0, 'Invoice details', Icons.receipt_long_rounded),
                  (1, 'Website', Icons.language_rounded),
                  (2, 'AI provider', Icons.auto_awesome_rounded),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(icon, size: 18),
                      label: Text(label),
                      selected: _tab == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _InvoiceTab(actions: widget.actions),
                AdminSiteTab(load: widget.siteLoad, save: widget.siteSave),
                _AiTab(actions: widget.actions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------- Invoice details

class _InvoiceTab extends StatefulWidget {
  const _InvoiceTab({required this.actions});

  final SettingsActions actions;

  @override
  State<_InvoiceTab> createState() => _InvoiceTabState();
}

class _InvoiceTabState extends State<_InvoiceTab> {
  final _company = TextEditingController();
  final _address = TextEditingController();
  final _gstin = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _tax = TextEditingController();
  final _prefix = TextEditingController();
  final _gst = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  List<TextEditingController> get _all => [
    _company,
    _address,
    _gstin,
    _email,
    _phone,
    _tax,
    _prefix,
    _gst,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(InvoiceSettings s) {
    _company.text = s.companyName;
    _address.text = s.address;
    _gstin.text = s.gstin;
    _email.text = s.email;
    _phone.text = s.phone;
    _tax.text = s.taxDetails;
    _prefix.text = s.invoicePrefix;
    _gst.text = '${s.gstRate}';
  }

  Future<void> _load() async {
    try {
      final s = await widget.actions.invoiceLoad();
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

  // Problems shown under the field itself, by field.
  String? _gstError;
  String? _emailError;

  Future<void> _save() async {
    final gst = int.tryParse(_gst.text.trim());
    final email = _email.text.trim();
    final gstError = (gst == null || gst < 0 || gst > 100)
        ? "GST rate must be a number from 0 to 100."
        : null;
    final emailError =
        email.isNotEmpty &&
            !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? 'Enter a valid email address.'
        : null;
    if (gstError != null || emailError != null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _gstError = gstError;
        _emailError = emailError;
      });
      return;
    }
    setState(() {
      _gstError = null;
      _emailError = null;
    });
    setState(() => _saving = true);
    try {
      String? blank(TextEditingController c) =>
          c.text.trim().isEmpty ? null : c.text.trim();
      final s = await widget.actions.invoiceSave({
        'company_name': blank(_company),
        'address': blank(_address),
        'gstin': blank(_gstin),
        'email': blank(_email),
        'phone': blank(_phone),
        'tax_details': blank(_tax),
        'invoice_prefix': blank(_prefix),
        'gst_rate': gst,
      });
      if (!mounted) return;
      setState(() => _fill(s));
      _message('Settings saved');
    } catch (e) {
      _message(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? type,
    int lines = 1,
    String? error,
    VoidCallback? onEdit,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: type,
        minLines: 1,
        maxLines: lines,
        onChanged: onEdit == null ? null : (_) => onEdit(),
        decoration: adminInput(
          label,
        ).copyWith(fillColor: surface, errorText: error),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SkeletonList(count: 3, itemHeight: 120, headerHeight: 90);
    }
    if (_error != null) {
      return SingleChildScrollView(
        child: AdminMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load settings',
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
              Text(
                'Printed on every invoice',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const SizedBox(height: 12),
              _field(_company, 'Company name'),
              _field(_address, 'Address', lines: 3),
              _field(_gstin, 'GSTIN'),
              _field(
                _email,
                'Email',
                type: TextInputType.emailAddress,
                error: _emailError,
                onEdit: () {
                  if (_emailError != null) setState(() => _emailError = null);
                },
              ),
              _field(_phone, 'Phone', type: TextInputType.phone),
              _field(_tax, 'Tax details'),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _field(_prefix, 'Invoice prefix')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      _gst,
                      'GST %',
                      type: TextInputType.number,
                      error: _gstError,
                      onEdit: () {
                        if (_gstError != null) setState(() => _gstError = null);
                      },
                    ),
                  ),
                ],
              ),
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
                    : const Text('Save settings'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------- AI provider

class _AiTab extends StatefulWidget {
  const _AiTab({required this.actions});

  final SettingsActions actions;

  @override
  State<_AiTab> createState() => _AiTabState();
}

class _AiTabState extends State<_AiTab> {
  AiSettingsData? _data;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _active = false;
  String? _provider;
  final Map<String, TextEditingController> _keys = {};
  final Map<String, TextEditingController> _models = {};
  final Map<String, TextEditingController> _balances = {};
  final _imageModel = TextEditingController();
  final _openaiImage = TextEditingController();
  String? _testing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      ..._keys.values,
      ..._models.values,
      ..._balances.values,
      _imageModel,
      _openaiImage,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(AiSettingsData d) {
    _data = d;
    _active = d.isActive;
    _provider = d.activeProvider;
    for (final p in d.providers) {
      _keys.putIfAbsent(p.key, () => TextEditingController()).clear();
      _models.putIfAbsent(p.key, () => TextEditingController()).text = p.model;
      _balances.putIfAbsent(p.key, () => TextEditingController()).text =
          p.balance == null ? '' : _money(p.balance!);
    }
    _imageModel.text = d.geminiImageModel;
    _openaiImage.text = d.openaiImageModel;
  }

  Future<void> _load() async {
    try {
      final d = await widget.actions.aiLoad();
      if (!mounted) return;
      setState(() {
        _apply(d);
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

  /// 50 for 50.0, 12.5 for 12.5.
  static String _money(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _save() async {
    final d = _data;
    if (d == null) return;
    // A balance is a plain number, 0 or more. Blank means none entered.
    final balances = <String, double?>{};
    for (final p in d.providers) {
      final text = _balances[p.key]!.text.trim();
      final n = text.isEmpty ? null : double.tryParse(text);
      if (text.isNotEmpty && (n == null || n < 0)) {
        HapticFeedback.mediumImpact();
        _message(
          'The balance for ${_name(p.key)} must be a number, 0 or more.',
        );
        return;
      }
      balances[p.key] = n;
    }
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'is_active': _active,
        'active_provider': _provider,
        'gemini_image_model': _imageModel.text.trim(),
        if (_openaiImage.text.trim().isNotEmpty)
          'openai_image_model': _openaiImage.text.trim(),
        for (final p in d.providers) '${p.key}_balance': balances[p.key],
        for (final p in d.providers)
          '${p.key}_model': _models[p.key]!.text.trim(),
        for (final p in d.providers)
          if (_keys[p.key]!.text.trim().isNotEmpty)
            '${p.key}_api_key': _keys[p.key]!.text.trim(),
      };
      final saved = await widget.actions.aiSave(body);
      if (!mounted) return;
      setState(() => _apply(saved));
      _message('AI provider settings saved');
    } catch (e) {
      _message(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test(String provider) =>
      _runTest(provider, widget.actions.aiTest, 'Provider works');

  /// Asks for one small test image with the saved key and image model.
  Future<void> _testImage(String provider) =>
      _runTest(provider, widget.actions.aiTestImage, 'Image making works');

  Future<void> _runTest(
    String provider,
    Future<AiTestResult> Function(String) run,
    String okTitle,
  ) async {
    setState(() => _testing = provider);
    try {
      final r = await run(provider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(
            r.ok ? Icons.check_circle_rounded : Icons.error_rounded,
            color: r.ok ? good : bad,
          ),
          title: Text(r.ok ? okTitle : 'Test failed'),
          content: Text(r.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      _message(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _testing = null);
    }
  }

  String _name(String key) {
    switch (key) {
      case 'gemini':
        return 'Google Gemini';
      case 'anthropic':
        return 'Anthropic Claude';
      case 'openai':
        return 'OpenAI';
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (_loading) {
      return const SkeletonList(count: 3, itemHeight: 120, headerHeight: 90);
    }
    if (_error != null || d == null) {
      return SingleChildScrollView(
        child: AdminMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load AI settings',
          text: _error ?? '',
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
          // The card paints a white background; this carries the switch's ripple.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Use the provider chosen here',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: const Text(
                    'Off means the server .env keys are used',
                  ),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                Text(
                  d.effectiveProvider == null
                      ? 'Currently using: server .env keys'
                      : 'Currently using: ${_name(d.effectiveProvider!)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  d.canGenerateImages
                      ? 'Image generation is available.'
                      : 'Image generation needs a Gemini or OpenAI key.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final p in d.providers)
                      ChoiceChip(
                        label: Text(_name(p.key)),
                        selected: _provider == p.key,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _provider = p.key),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final p in d.providers)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _name(p.key),
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                    ),
                    AdminBadge(
                      p.hasKey
                          ? (p.keySource == 'env'
                                ? 'Key from .env'
                                : 'Key saved')
                          : 'No key',
                      p.hasKey ? good : warn,
                    ),
                  ],
                ),
                if (p.hasKey && (p.keyLast4 ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Ends with ${p.keyLast4}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: _models[p.key],
                  decoration: adminInput(
                    'Model',
                    hint: p.modelDefault,
                  ).copyWith(fillColor: surface),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _keys[p.key],
                  obscureText: true,
                  decoration: adminInput(
                    'API key',
                    hint: p.hasKey
                        ? 'Paste a new key to replace it'
                        : 'Paste the key',
                  ).copyWith(fillColor: surface),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _balances[p.key],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration:
                      adminInput(
                        'Balance loaded (USD)',
                        hint: 'e.g. 50',
                      ).copyWith(
                        fillColor: surface,
                        helperText:
                            'Providers do not tell us this, so enter it. AI '
                            'Insights shows balance minus spend.',
                        helperMaxLines: 3,
                      ),
                ),
                if (p.key == 'gemini') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _imageModel,
                    decoration: adminInput('Image model').copyWith(
                      fillColor: surface,
                      helperText:
                          'An image model, such as gemini-2.5-flash-image. '
                          'The text model above cannot make images.',
                      helperMaxLines: 3,
                    ),
                  ),
                ],
                if (p.key == 'openai') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _openaiImage,
                    decoration:
                        adminInput(
                          'Image model',
                          hint: d.openaiImageModel.isEmpty
                              ? 'gpt-image-1'
                              : d.openaiImageModel,
                        ).copyWith(
                          fillColor: surface,
                          helperText:
                              'The exact image model your OpenAI account has. '
                              'gpt-image-1 needs your organisation to be verified.',
                          helperMaxLines: 3,
                        ),
                  ),
                  if (d.openaiImageModels.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final m in d.openaiImageModels)
                            ActionChip(
                              label: Text(m),
                              onPressed: () =>
                                  setState(() => _openaiImage.text = m),
                            ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: (_testing != null || !p.hasKey)
                        ? null
                        : () => _test(p.key),
                    icon: _testing == p.key
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(
                      p.hasKey ? 'Test this provider' : 'Save a key to test',
                    ),
                  ),
                ),
                if (p.key == 'gemini' || p.key == 'openai')
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: (_testing != null || !p.hasKey)
                          ? null
                          : () => _testImage(p.key),
                      icon: const Icon(Icons.image_rounded, size: 18),
                      label: const Text('Test image making'),
                    ),
                  ),
              ],
            ),
          ),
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
              : const Text('Save AI settings'),
        ),
      ],
    );
  }
}
