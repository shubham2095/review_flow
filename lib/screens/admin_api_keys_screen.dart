import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_models.dart';
import '../models/admin_team_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/date_format.dart';
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';

/// What the API keys screen asks the server to do. Tests give their own.
class ApiKeyActions {
  const ApiKeyActions({
    this.load = AdminService.apiKeys,
    this.companies = _companies,
    this.create = AdminService.createApiKey,
    this.revoke = AdminService.revokeApiKey,
  });

  final Future<List<ApiKeyItem>> Function() load;
  final Future<List<AdminCompany>> Function() companies;
  final Future<NewApiKey> Function(String name, String companyId) create;
  final Future<void> Function(int id) revoke;
}

Future<List<AdminCompany>> _companies() async =>
    (await AdminService.companies()).companies;

/// Where a customer's CRM sends its requests.
String crmBase([String apiBase = kApiBase]) => '$apiBase/crm';

String crmPingExample([String apiBase = kApiBase]) =>
    'curl ${crmBase(apiBase)}/ping \\\n  -H "Authorization: Bearer YOUR_API_KEY"';

String crmSendExample([String apiBase = kApiBase]) =>
    'curl -X POST ${crmBase(apiBase)}/messages \\\n'
    '  -H "Authorization: Bearer YOUR_API_KEY" \\\n'
    '  -H "Content-Type: application/json" \\\n'
    '  -d \'{"to":"9198XXXXXXXX","type":"text","body":"Hello from our CRM"}\'';

/// One key for one customer's CRM or app. Each key only ever shows that
/// customer's own data.
class AdminApiKeysScreen extends StatefulWidget {
  const AdminApiKeysScreen({
    super.key,
    this.actions = const ApiKeyActions(),
    this.apiBase = kApiBase,
  });

  final ApiKeyActions actions;
  final String apiBase;

  @override
  State<AdminApiKeysScreen> createState() => _AdminApiKeysScreenState();
}

class _AdminApiKeysScreenState extends State<AdminApiKeysScreen> {
  List<ApiKeyItem> _keys = [];
  bool _loading = true;
  String? _error;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final k = await widget.actions.load();
      if (!mounted) return;
      setState(() {
        _keys = k;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    NoticeScope.show(context, text);
  }

  Future<void> _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.selectionClick();
    _snack(done);
  }

  Future<void> _create() async {
    final made = await showAdminSheet<NewApiKey>(
      context,
      (_) => _KeyForm(actions: widget.actions),
    );
    if (made == null || !mounted) return;
    // The key is shown only once: show it first, before the list is read
    // again (leaving the page while the list loads must not lose it).
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NewKeyDialog(made: made),
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _revoke(ApiKeyItem k) async {
    final ok = await adminConfirm(
      context,
      title: 'Revoke "${k.name}"?',
      text:
          'It stops working at once for any CRM or app using it. This cannot be undone.',
      action: 'Revoke key',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy.add(k.id));
    try {
      await widget.actions.revoke(k.id);
      _snack('API key revoked');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(k.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: royalIndigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.vpn_key_rounded),
        label: const Text('New API key'),
      ),
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading
            ? const SkeletonList(count: 4, itemHeight: 96, headerHeight: 40)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, left: 4),
                    child: Text(
                      'A key for each customer, for their CRM or app. It only shows that customer\'s own data.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ),
                  if (_error != null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load API keys',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (_keys.isEmpty)
                    const AdminMessage(
                      icon: Icons.vpn_key_outlined,
                      title: 'No API keys yet',
                      text: 'Make a key for a customer.',
                    )
                  else
                    for (var i = 0; i < _keys.length; i++)
                      FadeIn(
                        delay: i < 8 ? i * 40 : 0,
                        child: _KeyCard(
                          item: _keys[i],
                          busy: _busy.contains(_keys[i].id),
                          onRevoke: () => _revoke(_keys[i]),
                        ),
                      ),
                  const SizedBox(height: 8),
                  _DocsCard(apiBase: widget.apiBase, onCopy: _copy),
                ],
              ),
      ),
    );
  }
}

class _KeyCard extends StatelessWidget {
  const _KeyCard({
    required this.item,
    required this.busy,
    required this.onRevoke,
  });

  final ApiKeyItem item;
  final bool busy;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final k = item;
    Widget line(String text) => Text(
      text,
      style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  k.company.isEmpty ? 'Unknown customer' : k.company,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  k.masked.isEmpty ? k.name : '${k.name}  ·  ${k.masked}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 4),
                line(
                  k.createdAt == null
                      ? 'Created: unknown'
                      : 'Created ${fmtDateTime(k.createdAt!)}',
                ),
                line(
                  k.lastUsedAt == null
                      ? 'Never used'
                      : 'Last used ${fmtDateTime(k.lastUsedAt!)}',
                ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              onPressed: onRevoke,
              style: TextButton.styleFrom(foregroundColor: bad),
              child: Text('Revoke', semanticsLabel: 'Revoke ${k.name}'),
            ),
        ],
      ),
    );
  }
}

class _DocsCard extends StatelessWidget {
  const _DocsCard({required this.apiBase, required this.onCopy});

  final String apiBase;
  final Future<void> Function(String text, String done) onCopy;

  Widget _code(BuildContext context, String title, String code, String done) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: ink,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copy: $title',
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => onCopy(code, done),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1324),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Color(0xFFD7FFE9),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How a customer uses their key',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'The key goes in the Authorization header of every request.',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
          ),
          const SizedBox(height: 10),
          _code(context, 'Base address', crmBase(apiBase), 'Address copied'),
          _code(
            context,
            'Test a key',
            crmPingExample(apiBase),
            'Example copied',
          ),
          _code(
            context,
            'Send a WhatsApp message',
            crmSendExample(apiBase),
            'Example copied',
          ),
          Text(
            'GET /ping checks the key. GET /contacts lists contacts. POST /contacts adds or updates one. POST /messages sends a WhatsApp message. Free text only works inside the 24-hour WhatsApp window; to start a chat, send an approved template.',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
          ),
        ],
      ),
    );
  }
}

class _KeyForm extends StatefulWidget {
  const _KeyForm({required this.actions});

  final ApiKeyActions actions;

  @override
  State<_KeyForm> createState() => _KeyFormState();
}

class _KeyFormState extends State<_KeyForm> {
  final _name = TextEditingController();
  List<AdminCompany> _companies = [];
  bool _loading = true;
  String? _loadError;
  String? _companyId;
  bool _busy = false;
  String? _companyProblem;
  String? _nameProblem;
  String? _failure;

  @override
  void initState() {
    super.initState();
    _loadCompanies();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadCompanies() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final c = await widget.actions.companies();
      if (!mounted) return;
      setState(() => _companies = c);
    } catch (e) {
      if (mounted) setState(() => _loadError = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final companyProblem = _companyId == null ? 'Choose a customer.' : null;
    final nameProblem = name.isEmpty
        ? 'Give the key a name.'
        : (name.length > 60 ? 'At most 60 letters.' : null);
    setState(() {
      _companyProblem = companyProblem;
      _nameProblem = nameProblem;
      _failure = null;
    });
    if (companyProblem != null || nameProblem != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      final made = await widget.actions.create(name, _companyId!);
      if (mounted) Navigator.of(context).pop(made);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = friendlyException(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AdminSheetHeader('New API key'),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_loadError != null)
              AdminMessage(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load customers',
                text: _loadError!,
                onRetry: _loadCompanies,
              )
            else if (_companies.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No customers yet. Add a company first.'),
              )
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _companyId,
                isExpanded: true,
                decoration: adminInput(
                  'Customer',
                ).copyWith(errorText: _companyProblem),
                items: [
                  for (final c in _companies)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(
                        c.ownerEmail.isEmpty
                            ? c.name
                            : '${c.name} (${c.ownerEmail})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _companyId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                maxLength: 60,
                decoration: adminInput(
                  'Key name',
                  hint: 'Their CRM, Zapier',
                ).copyWith(errorText: _nameProblem, counterText: ''),
              ),
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _failure!,
                    style: GoogleFonts.plusJakartaSans(
                      color: bad,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _create,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Generate key'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows a new key once. It cannot be closed by tapping outside, so it is not
/// lost by accident.
class _NewKeyDialog extends StatefulWidget {
  const _NewKeyDialog({required this.made});

  final NewApiKey made;

  @override
  State<_NewKeyDialog> createState() => _NewKeyDialogState();
}

class _NewKeyDialogState extends State<_NewKeyDialog> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.made.key));
    HapticFeedback.selectionClick();
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.made;
    return AlertDialog(
      title: Text(
        m.company.isEmpty ? 'New API key' : 'New API key for ${m.company}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Copy it now and give it to the customer. It is shown only once and cannot be seen again. If it is lost, revoke it and make a new one.',
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1324),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                m.key,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  color: Color(0xFFD7FFE9),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _copy,
          icon: Icon(
            _copied ? Icons.check_rounded : Icons.copy_rounded,
            size: 18,
          ),
          label: Text(_copied ? 'Copied' : 'Copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
