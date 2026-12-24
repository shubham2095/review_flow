import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_team_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/date_format.dart';
import '../widgets/fade_in.dart';
import '../widgets/skeleton.dart';

/// What the BDM screen asks the server to do. Tests give their own.
class BdmActions {
  const BdmActions({
    this.load = AdminService.bdms,
    this.save = AdminService.saveBdm,
    this.delete = AdminService.deleteBdm,
  });

  final Future<List<BdmUser>> Function() load;
  final Future<void> Function(String? id, Map<String, dynamic> body) save;
  final Future<void> Function(String id) delete;
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Business Development Manager logins: add, change, disable, remove.
class AdminBdmScreen extends StatefulWidget {
  const AdminBdmScreen({super.key, this.actions = const BdmActions()});

  final BdmActions actions;

  @override
  State<AdminBdmScreen> createState() => _AdminBdmScreenState();
}

class _AdminBdmScreenState extends State<AdminBdmScreen> {
  List<BdmUser> _bdms = [];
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
      final b = await widget.actions.load();
      if (!mounted) return;
      setState(() {
        _bdms = b;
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

  Future<void> _form([BdmUser? b]) async {
    final saved = await showAdminSheet<bool>(
      context,
      (_) => _BdmForm(bdm: b, actions: widget.actions),
    );
    if (saved == true) {
      _snack(
        b == null
            ? 'BDM added. They can sign in with that email and password.'
            : 'BDM updated',
      );
      await _load();
    }
  }

  Future<void> _toggle(BdmUser b) async {
    final disable = b.isActive;
    if (disable) {
      final ok = await adminConfirm(
        context,
        title: 'Disable ${b.name}?',
        text: 'They cannot sign in until you enable them again.',
        action: 'Disable',
        danger: true,
      );
      if (!ok) return;
    }
    setState(() => _busy.add(b.id));
    try {
      await widget.actions.save(b.id, {
        'status': disable ? 'disabled' : 'active',
      });
      _snack(disable ? 'BDM disabled' : 'BDM enabled');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(b.id));
    }
  }

  Future<void> _delete(BdmUser b) async {
    final ok = await adminConfirm(
      context,
      title: 'Remove ${b.name}?',
      text: 'They will no longer be able to sign in. This cannot be undone.',
      action: 'Remove',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy.add(b.id));
    try {
      await widget.actions.delete(b.id);
      _snack('BDM removed');
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(b.id));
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
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add BDM'),
      ),
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading
            ? const SkeletonList(count: 4, itemHeight: 84, headerHeight: 40)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, left: 4),
                    child: Text(
                      'Each BDM signs in with their own email and password.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ),
                  if (_error != null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load the BDM team',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (_bdms.isEmpty)
                    const AdminMessage(
                      icon: Icons.groups_outlined,
                      title: 'No BDMs yet',
                      text: 'Add the first BDM login.',
                    )
                  else
                    for (var i = 0; i < _bdms.length; i++)
                      FadeIn(
                        delay: i < 8 ? i * 40 : 0,
                        child: _BdmCard(
                          bdm: _bdms[i],
                          busy: _busy.contains(_bdms[i].id),
                          onEdit: () => _form(_bdms[i]),
                          onToggle: () => _toggle(_bdms[i]),
                          onDelete: () => _delete(_bdms[i]),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _BdmCard extends StatelessWidget {
  const _BdmCard({
    required this.bdm,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final BdmUser bdm;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final b = bdm;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        b.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AdminBadge(
                      b.isActive ? 'Active' : 'Disabled',
                      b.isActive ? good : bad,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  b.phone.isEmpty ? b.email : '${b.email}  ·  ${b.phone}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: muted,
                  ),
                ),
                Text(
                  b.lastLoginAt == null
                      ? 'Never signed in'
                      : 'Last login ${fmtDateTime(b.lastLoginAt!)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: muted,
                  ),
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
              tooltip: 'More for ${b.name}',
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
                  child: Text(b.isActive ? 'Disable login' : 'Enable login'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Remove', style: TextStyle(color: bad)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BdmForm extends StatefulWidget {
  const _BdmForm({required this.bdm, required this.actions});

  final BdmUser? bdm;
  final BdmActions actions;

  @override
  State<_BdmForm> createState() => _BdmFormState();
}

class _BdmFormState extends State<_BdmForm> {
  late final _name = TextEditingController(text: widget.bdm?.name ?? '');
  late final _email = TextEditingController(text: widget.bdm?.email ?? '');
  late final _phone = TextEditingController(text: widget.bdm?.phone ?? '');
  final _password = TextEditingController();
  late bool _active = widget.bdm?.isActive ?? true;
  bool _showPassword = false;
  bool _busy = false;
  final Map<String, String> _problems = {};
  String? _failure;

  bool get _editing => widget.bdm != null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = <String, String>{};
    if (_name.text.trim().isEmpty) p['name'] = 'Enter the name.';
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      p['email'] = 'Enter a valid email address.';
    }
    final pw = _password.text;
    if (!_editing && pw.length < 8) {
      p['password'] = 'At least 8 characters.';
    } else if (_editing && pw.isNotEmpty && pw.length < 8) {
      p['password'] = 'At least 8 characters, or leave it empty to keep it.';
    }
    if (_phone.text.trim().length > 32) p['phone'] = 'At most 32 characters.';
    setState(() {
      _problems
        ..clear()
        ..addAll(p);
      _failure = null;
    });
    if (p.isNotEmpty) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.actions.save(widget.bdm?.id, {
        'name': _name.text.trim(),
        'email': email,
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        if (_editing) 'status': _active ? 'active' : 'disabled',
        if (pw.isNotEmpty) 'password': pw,
      });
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
            AdminSheetHeader(_editing ? 'Edit BDM' : 'Add a BDM'),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: adminInput(
                'Name',
              ).copyWith(errorText: _problems['name']),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: adminInput(
                'Email (their login)',
              ).copyWith(errorText: _problems['email']),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: !_showPassword,
              autocorrect: false,
              enableSuggestions: false,
              decoration:
                  adminInput(
                    _editing
                        ? 'New password (leave empty to keep)'
                        : 'Password',
                    hint: 'At least 8 characters',
                  ).copyWith(
                    errorText: _problems['password'],
                    errorMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: _showPassword
                          ? 'Hide password'
                          : 'Show password',
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                      ),
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                    ),
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: adminInput(
                'Phone (optional)',
              ).copyWith(errorText: _problems['phone']),
            ),
            if (_editing)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Can sign in'),
                subtitle: const Text('Off disables the login'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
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
                  : Text(_editing ? 'Save changes' : 'Create BDM login'),
            ),
          ],
        ),
      ),
    );
  }
}
