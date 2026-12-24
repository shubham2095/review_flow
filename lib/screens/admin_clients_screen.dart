import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_site_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_image_field.dart';
import '../widgets/admin_ui.dart';
import '../widgets/brand_kit_card.dart' show PickedLogo;
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';

/// What the clients screen asks the server to do. Tests give their own.
class ClientActions {
  const ClientActions({
    this.load = AdminService.siteClients,
    this.save = AdminService.saveSiteClient,
    this.delete = AdminService.deleteSiteClient,
    this.pick = pickSiteImage,
    this.upload = AdminService.uploadSiteImage,
  });

  final Future<List<SiteClient>> Function() load;
  final Future<SiteClient> Function(String? id, Map<String, dynamic> body) save;
  final Future<void> Function(String id) delete;
  final Future<PickedLogo?> Function() pick;
  final Future<String> Function(List<int> bytes, String name) upload;
}

/// The brands shown in "Our Clients" on the public website.
class AdminClientsScreen extends StatefulWidget {
  const AdminClientsScreen({super.key, this.actions = const ClientActions()});

  final ClientActions actions;

  @override
  State<AdminClientsScreen> createState() => _AdminClientsScreenState();
}

class _AdminClientsScreenState extends State<AdminClientsScreen> {
  List<SiteClient> _clients = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await widget.actions.load();
      if (!mounted) return;
      setState(() {
        _clients = c;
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

  Future<void> _form([SiteClient? c]) async {
    final saved = await showAdminSheet<bool>(
      context,
      (_) => _ClientForm(client: c, actions: widget.actions),
    );
    if (saved == true) {
      _snack(c == null ? 'Client added' : 'Client updated');
      await _load();
    }
  }

  Future<void> _toggle(SiteClient c) async {
    setState(() => _busy.add(c.id));
    try {
      await widget.actions.save(c.id, c.toBody(isActive: !c.isActive));
      _snack(c.isActive ? 'Hidden from the website' : 'Shown on the website');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  Future<void> _delete(SiteClient c) async {
    final ok = await adminConfirm(
      context,
      title: 'Remove ${c.name}?',
      text: 'It disappears from "Our Clients" on the website.',
      action: 'Remove',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy.add(c.id));
    try {
      await widget.actions.delete(c.id);
      _snack('Client removed');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surface,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        backgroundColor: royalIndigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add client'),
      ),
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading
            ? const SkeletonList(count: 5, itemHeight: 84, headerHeight: 40)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, left: 4),
                    child: Text(
                      _clients.isEmpty
                          ? 'Brands shown in "Our Clients" on your website.'
                          : '${_clients.length} ${_clients.length == 1 ? 'client' : 'clients'} on the website',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ),
                  if (_error != null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load clients',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (_clients.isEmpty)
                    const AdminMessage(
                      icon: Icons.storefront_outlined,
                      title: 'No clients yet',
                      text: 'Add your first client. It shows on the website.',
                    )
                  else
                    for (var i = 0; i < _clients.length; i++)
                      FadeIn(
                        delay: i < 8 ? i * 40 : 0,
                        child: _ClientCard(
                          client: _clients[i],
                          busy: _busy.contains(_clients[i].id),
                          onEdit: () => _form(_clients[i]),
                          onToggle: () => _toggle(_clients[i]),
                          onDelete: () => _delete(_clients[i]),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({
    required this.client,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final SiteClient client;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = client;
    final initial = c.name.trim().isEmpty
        ? '?'
        : c.name.trim()[0].toUpperCase();
    return Opacity(
      opacity: c.isActive ? 1 : 0.6,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        decoration: cardDecoration(),
        child: Row(
          children: [
            Container(
              width: 76,
              height: 56,
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: track),
              ),
              child: AdminThumb(
                url: c.logoUrl,
                fallback: Center(
                  child: Text(
                    initial,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: muted,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: ink,
                    ),
                  ),
                  if (c.website.isNotEmpty)
                    Text(
                      c.website,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  if (!c.isActive)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: AdminBadge('Hidden', warn),
                    ),
                ],
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              PopupMenuButton<String>(
                tooltip: 'More for ${c.name}',
                onSelected: (v) {
                  switch (v) {
                    case 'edit':
                      onEdit();
                    case 'toggle':
                      onToggle();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(
                      c.isActive ? 'Hide from website' : 'Show on website',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Remove', style: TextStyle(color: bad)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ClientForm extends StatefulWidget {
  const _ClientForm({required this.client, required this.actions});

  final SiteClient? client;
  final ClientActions actions;

  @override
  State<_ClientForm> createState() => _ClientFormState();
}

class _ClientFormState extends State<_ClientForm> {
  late final _name = TextEditingController(text: widget.client?.name ?? '');
  late final _logo = TextEditingController(text: widget.client?.logoUrl ?? '');
  late final _website = TextEditingController(
    text: widget.client?.website ?? '',
  );
  late final _order = TextEditingController(
    text: '${widget.client?.sortOrder ?? 0}',
  );
  late bool _active = widget.client?.isActive ?? true;
  bool _busy = false;
  String? _nameProblem;
  String? _logoProblem;
  String? _websiteProblem;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _logo.dispose();
    _website.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final nameProblem = name.isEmpty
        ? 'Enter the client name.'
        : (name.length > 160 ? 'At most 160 letters.' : null);
    final logoProblem = siteLinkProblem(_logo.text);
    final websiteProblem = siteLinkProblem(_website.text);
    setState(() {
      _nameProblem = nameProblem;
      _logoProblem = logoProblem;
      _websiteProblem = websiteProblem;
      _failure = null;
    });
    if (nameProblem != null || logoProblem != null || websiteProblem != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.actions.save(
        widget.client?.id,
        SiteClient(
          id: widget.client?.id ?? '',
          name: name,
          logoUrl: _logo.text,
          website: _website.text,
          sortOrder: int.tryParse(_order.text.trim()) ?? 0,
          isActive: _active,
        ).toBody(),
      );
      if (mounted) Navigator.of(context).pop(true);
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
            AdminSheetHeader(
              widget.client == null ? 'Add a client' : 'Edit client',
            ),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: adminInput(
                'Client or brand name',
                hint: 'Acme Dental Care',
              ).copyWith(errorText: _nameProblem),
            ),
            const SizedBox(height: 12),
            AdminImageField(
              controller: _logo,
              label: 'Logo address',
              uploadLabel: 'Upload logo',
              problem: _logoProblem,
              pick: widget.actions.pick,
              upload: widget.actions.upload,
            ),
            const SizedBox(height: 4),
            Text(
              'A transparent PNG works best. An SVG can be pasted as an address.',
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _website,
              keyboardType: TextInputType.url,
              decoration: adminInput(
                'Website (optional)',
                hint: 'https://client.com',
              ).copyWith(errorText: _websiteProblem),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _order,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: adminInput('Order (0 shows first)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show on the website'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (_failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _failure!,
                  style: GoogleFonts.plusJakartaSans(
                    color: bad,
                    fontSize: 12.5,
                  ),
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.client == null ? 'Add client' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
