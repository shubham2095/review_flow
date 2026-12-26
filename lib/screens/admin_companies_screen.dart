import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/admin_models.dart';
import '../services/admin_service.dart';
import '../services/api_service.dart';
import '../theme/brand.dart';
import '../widgets/admin_ui.dart';
import '../widgets/skeleton.dart';
import '../widgets/date_format.dart';
import '../widgets/fade_in.dart';
import 'admin_company_filters.dart';

/// What the companies screen asks the server to do. Tests give their own.
class CompanyActions {
  const CompanyActions({
    this.load = AdminService.companies,
    this.assignPlan = _assignPlanOnServer,
    this.setLocationLimit = AdminService.setLocationLimit,
    this.setLeadFlow = AdminService.setLeadFlow,
  });

  final Future<({List<AdminCompany> companies, List<AdminPlanOption> plans})>
  Function()
  load;
  final Future<void> Function(String id, String planId, {int? months})
  assignPlan;
  final Future<({int? override, int? effective})> Function(
    String id,
    Object? limit,
  )
  setLocationLimit;
  final Future<String> Function(String id, bool enabled) setLeadFlow;
}

Future<void> _assignPlanOnServer(String id, String planId, {int? months}) =>
    AdminService.assignPlan(id, planId, months: months);

/// All companies (tenants) on the platform.
class AdminCompaniesScreen extends StatefulWidget {
  const AdminCompaniesScreen({
    super.key,
    this.filterRequest,
    this.actions = const CompanyActions(),
  });

  final CompanyActions actions;

  /// How the dashboard narrows this list. It is read once, then cleared.
  final ValueNotifier<AdminCompanyFilter?>? filterRequest;

  @override
  State<AdminCompaniesScreen> createState() => _AdminCompaniesScreenState();
}

class _AdminCompaniesScreenState extends State<AdminCompaniesScreen> {
  List<AdminCompany> _companies = [];
  List<AdminPlanOption> _plans = [];
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();
  AdminCompanyStatus _status = AdminCompanyStatus.all;
  String? _plan;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    widget.filterRequest?.addListener(_takeRequest);
    _takeRequest();
    _load();
  }

  @override
  void dispose() {
    widget.filterRequest?.removeListener(_takeRequest);
    _search.dispose();
    super.dispose();
  }

  /// Applies a filter sent from the dashboard, once.
  void _takeRequest() {
    final f = widget.filterRequest?.value;
    if (f == null) return;
    widget.filterRequest!.value = null;
    _search.text = f.query;
    if (mounted) {
      setState(() {
        _status = f.status;
        _plan = f.plan;
      });
    } else {
      _status = f.status;
      _plan = f.plan;
    }
  }

  Future<void> _load() async {
    try {
      final r = await widget.actions.load();
      if (!mounted) return;
      setState(() {
        _companies = r.companies;
        _plans = r.plans;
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

  Future<void> _run(
    AdminCompany c,
    Future<void> Function() action,
    String done,
  ) async {
    setState(() => _busy.add(c.id));
    try {
      await action();
      // An action that already said something specific passes no message.
      if (done.isNotEmpty) _snack(done);
      await _load();
    } catch (e) {
      _snack(friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  Future<void> _form([AdminCompany? c]) async {
    final saved = await showAdminSheet<bool>(
      context,
      (_) => _CompanyForm(company: c, plans: _plans),
    );
    if (saved == true) {
      _snack(c == null ? 'Company created' : 'Company updated');
      await _load();
    }
  }

  Future<void> _assignPlan(AdminCompany c) async {
    final choice = await showAdminSheet<PlanChoice>(
      context,
      (_) => CompanyPlanSheet(company: c, plans: _plans),
    );
    if (choice == null) return;
    if (!mounted) return;
    if (choice.planId.isEmpty) {
      // Taking a plan away switches the company's features off at once.
      final ok = await adminConfirm(
        context,
        title: 'Remove the plan?',
        text: '${c.name} will have no plan. Its plan features stop working.',
        action: 'Remove plan',
        danger: true,
      );
      if (!ok) return;
    }
    await _run(
      c,
      () =>
          widget.actions.assignPlan(c.id, choice.planId, months: choice.months),
      choice.planId.isEmpty ? 'Plan removed' : 'Plan assigned',
    );
  }

  /// A company's own GBP location limit, instead of the plan's.
  Future<void> _setLocationLimit(AdminCompany c) async {
    final choice = await showAdminSheet<LocationLimitChoice>(
      context,
      (_) => LocationLimitSheet(company: c),
    );
    if (choice == null) return;
    await _run(
      c,
      () => widget.actions.setLocationLimit(c.id, choice.value),
      'Location limit updated',
    );
  }

  /// Turns the one-click GBP Lead Automation funnel on or off. It can be
  /// switched back at any time, so it does not ask first.
  Future<void> _toggleLeadFlow(AdminCompany c) async {
    await _run(c, () async {
      _snack(await widget.actions.setLeadFlow(c.id, !c.leadFlowEnabled));
    }, '');
  }

  Future<void> _addCredits(AdminCompany c) async {
    final amount = await showAdminSheet<int>(
      context,
      (_) => _CreditsSheet(name: c.name),
    );
    if (amount == null) return;
    await _run(c, () async {
      final balance = await AdminService.addCredits(c.id, amount);
      _snack('Added $amount credits. Balance: $balance');
    }, '');
  }

  Future<void> _toggle(AdminCompany c) async {
    final suspend = !c.suspended;
    final ok = await adminConfirm(
      context,
      title: suspend ? 'Suspend ${c.name}?' : 'Reactivate ${c.name}?',
      text: suspend
          ? 'Their users will be blocked until you reactivate the company.'
          : 'Their users will be able to sign in again.',
      action: suspend ? 'Suspend' : 'Reactivate',
      danger: suspend,
    );
    if (!ok) return;
    await _run(
      c,
      () => AdminService.toggleCompany(c.id),
      suspend ? 'Company suspended' : 'Company reactivated',
    );
  }

  /// Frees every location slot of a company and disconnects all their synced
  /// locations, so they can connect again and choose afresh (support tool for
  /// a company that connected the wrong locations). Nothing is deleted and the
  /// plan's limit does not change.
  Future<void> _resetLocations(AdminCompany c) async {
    final ok = await adminConfirm(
      context,
      title: 'Reset the locations of ${c.name}?',
      text:
          'Every location slot is freed and all their synced locations are '
          'disconnected. Nothing is deleted, and their plan limit does not '
          'change. They can connect again and choose which locations to use.',
      action: 'Reset locations',
      danger: true,
    );
    if (!ok) return;
    await _run(c, () async {
      _snack(await AdminService.resetLocations(c.id));
    }, '');
  }

  Future<void> _delete(AdminCompany c) async {
    final ok = await adminConfirm(
      context,
      title: 'Delete ${c.name}?',
      text: 'The company and its workspace are removed. This cannot be undone.',
      action: 'Delete',
      danger: true,
    );
    if (!ok) return;
    await _run(c, () => AdminService.deleteCompany(c.id), 'Company deleted');
  }

  List<AdminCompany> get _visible => filterCompanies(
    _companies,
    AdminCompanyFilter(status: _status, plan: _plan, query: _search.text),
  );

  bool get _filtering =>
      _status != AdminCompanyStatus.all ||
      _plan != null ||
      _search.text.trim().isNotEmpty;

  void _clearFilters() => setState(() {
    _status = AdminCompanyStatus.all;
    _plan = null;
    _search.clear();
  });

  /// The full details of one company, with every action.
  Future<void> _details(AdminCompany c) async {
    final action = await showAdminSheet<String>(
      context,
      (_) => CompanyDetailsSheet(company: c),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'edit':
        await _form(c);
      case 'plan':
        await _assignPlan(c);
      case 'credits':
        await _addCredits(c);
      case 'users':
        await showAdminSheet<void>(context, (_) => _UsersSheet(company: c));
      case 'toggle':
        await _toggle(c);
      case 'reset':
        await _resetLocations(c);
      case 'limit':
        await _setLocationLimit(c);
      case 'lead':
        await _toggleLeadFlow(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;

    return Scaffold(
      backgroundColor: surface,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _form(),
        backgroundColor: royalIndigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_business_rounded),
        label: const Text('New company'),
      ),
      body: RefreshIndicator(
        color: brand,
        onRefresh: _load,
        child: _loading
            ? const SkeletonList(count: 5, itemHeight: 92, headerHeight: 52)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: adminInput('Search companies or owners')
                        .copyWith(
                          prefixIcon: const Icon(Icons.search_rounded),
                          fillColor: Colors.white,
                        ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in AdminCompanyStatus.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(s.label),
                              selected: _status == s,
                              onSelected: (_) => setState(() => _status = s),
                            ),
                          ),
                        if (_plans.isNotEmpty)
                          PopupMenuButton<String?>(
                            tooltip: 'Filter by plan',
                            onSelected: (v) => setState(() => _plan = v),
                            itemBuilder: (_) => [
                              const PopupMenuItem<String?>(
                                value: null,
                                child: Text('Any plan'),
                              ),
                              for (final p in _plans)
                                PopupMenuItem<String?>(
                                  value: p.name,
                                  child: Text(p.name),
                                ),
                            ],
                            child: Chip(
                              avatar: const Icon(
                                Icons.workspace_premium_rounded,
                                size: 16,
                              ),
                              label: Text(_plan == null ? 'Any plan' : _plan!),
                              backgroundColor: _plan == null
                                  ? null
                                  : brand.withValues(alpha: 0.12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _filtering
                                ? '${list.length} of ${_companies.length} companies'
                                : '${_companies.length} companies',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: muted,
                            ),
                          ),
                        ),
                        if (_filtering)
                          TextButton(
                            onPressed: _clearFilters,
                            child: const Text('Clear filters'),
                          ),
                      ],
                    ),
                  ),
                  if (_error != null)
                    AdminMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load companies',
                      text: _error!,
                      onRetry: _load,
                    )
                  else if (list.isEmpty)
                    const AdminMessage(
                      icon: Icons.business_outlined,
                      title: 'No companies found',
                    )
                  else
                    for (var i = 0; i < list.length; i++)
                      FadeIn(
                        delay: i < 8 ? i * 40 : 0,
                        child: _CompanyCard(
                          company: list[i],
                          busy: _busy.contains(list[i].id),
                          onOpen: () => _details(list[i]),
                          onEdit: () => _form(list[i]),
                          onPlan: () => _assignPlan(list[i]),
                          onCredits: () => _addCredits(list[i]),
                          onUsers: () => showAdminSheet<void>(
                            context,
                            (_) => _UsersSheet(company: list[i]),
                          ),
                          onToggle: () => _toggle(list[i]),
                          onResetLocations: () => _resetLocations(list[i]),
                          onLocationLimit: () => _setLocationLimit(list[i]),
                          onLeadFlow: () => _toggleLeadFlow(list[i]),
                          onDelete: () => _delete(list[i]),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({
    required this.company,
    required this.busy,
    required this.onOpen,
    required this.onEdit,
    required this.onPlan,
    required this.onCredits,
    required this.onUsers,
    required this.onToggle,
    required this.onResetLocations,
    required this.onLocationLimit,
    required this.onLeadFlow,
    required this.onDelete,
  });

  final AdminCompany company;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onPlan;
  final VoidCallback onCredits;
  final VoidCallback onUsers;
  final VoidCallback onToggle;
  final VoidCallback onResetLocations;
  final VoidCallback onLocationLimit;
  final VoidCallback onLeadFlow;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = company;
    final agents = agentsLabel(c);
    final trial = trialLabel(c);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: cardDecoration(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: ink,
                        ),
                      ),
                    ),
                    AdminBadge(c.status, adminStatusColor(c.status)),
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
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          switch (v) {
                            case 'edit':
                              onEdit();
                            case 'plan':
                              onPlan();
                            case 'credits':
                              onCredits();
                            case 'users':
                              onUsers();
                            case 'toggle':
                              onToggle();
                            case 'reset':
                              onResetLocations();
                            case 'limit':
                              onLocationLimit();
                            case 'lead':
                              onLeadFlow();
                            case 'delete':
                              onDelete();
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit details'),
                          ),
                          const PopupMenuItem(
                            value: 'plan',
                            child: Text('Change plan'),
                          ),
                          const PopupMenuItem(
                            value: 'credits',
                            child: Text('Add credits'),
                          ),
                          const PopupMenuItem(
                            value: 'users',
                            child: Text('Users and passwords'),
                          ),
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(c.suspended ? 'Reactivate' : 'Suspend'),
                          ),
                          const PopupMenuItem(
                            value: 'limit',
                            child: Text('Location limit'),
                          ),
                          PopupMenuItem(
                            value: 'lead',
                            child: Text(
                              c.leadFlowEnabled
                                  ? 'Turn Lead Automation off'
                                  : 'Turn Lead Automation on',
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'reset',
                            child: Text('Reset locations'),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete', style: TextStyle(color: bad)),
                          ),
                        ],
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.ownerName.isEmpty
                            ? c.ownerEmail
                            : '${c.ownerName}  ·  ${c.ownerEmail}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _Meta(
                            Icons.workspace_premium_rounded,
                            c.planName ?? 'No plan',
                            c.planName == null ? warn : royalIndigo,
                          ),
                          _Meta(
                            Icons.people_alt_rounded,
                            '${c.usersCount} users',
                            muted,
                          ),
                          _Meta(Icons.support_agent_rounded, agents, muted),
                          _Meta(
                            Icons.place_rounded,
                            c.hasCustomLocationLimit
                                ? '${c.locationLimitLabel} (custom)'
                                : c.locationLimitLabel,
                            c.hasCustomLocationLimit ? royalIndigo : muted,
                          ),
                          if (c.leadFlowEnabled)
                            const _Meta(
                              Icons.bolt_rounded,
                              'Lead Automation on',
                              good,
                            ),
                          if (trial != null)
                            _Meta(Icons.hourglass_bottom_rounded, trial, warn),
                          if (c.createdAt != null)
                            _Meta(
                              Icons.event_rounded,
                              'Joined ${fmtDate(c.createdAt!)}',
                              muted,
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
    );
  }
}

/// Everything about one company in one place, with a button for each thing
/// that can be done. Pops with the action's name.
class CompanyDetailsSheet extends StatelessWidget {
  const CompanyDetailsSheet({super.key, required this.company});

  final AdminCompany company;

  Widget _row(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label $value',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 104,
              child: Text(
                label,
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: muted),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = company;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminSheetHeader(c.name),
            Align(
              alignment: Alignment.centerLeft,
              child: AdminBadge(c.status, adminStatusColor(c.status)),
            ),
            const SizedBox(height: 14),
            _row('Plan', c.planName ?? 'No plan'),
            _row('Owner', c.ownerName),
            _row('Email', c.ownerEmail),
            _row('Users', '${c.usersCount}'),
            _row('Agents', agentsLabel(c)),
            _row(
              'GBP locations',
              c.hasCustomLocationLimit
                  ? '${c.locationLimitLabel} (set by you)'
                  : '${c.locationLimitLabel} (from the plan)',
            ),
            _row('Lead Automation', c.leadFlowEnabled ? 'On' : 'Off'),
            _row('Trial', trialLabel(c) ?? ''),
            _row('Joined', c.createdAt == null ? '' : fmtDate(c.createdAt!)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'plan'),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                  label: const Text('Change plan'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'credits'),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Add credits'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'users'),
                  icon: const Icon(Icons.people_alt_rounded, size: 18),
                  label: const Text('Users'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'edit'),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Edit'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'limit'),
                  icon: const Icon(Icons.place_rounded, size: 18),
                  label: const Text('Location limit'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'lead'),
                  icon: Icon(
                    c.leadFlowEnabled
                        ? Icons.bolt_rounded
                        : Icons.bolt_outlined,
                    size: 18,
                  ),
                  label: Text(
                    c.leadFlowEnabled
                        ? 'Lead Automation: on'
                        : 'Lead Automation: off',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'reset'),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset locations'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              style: c.suspended
                  ? null
                  : FilledButton.styleFrom(backgroundColor: bad),
              onPressed: () => Navigator.pop(context, 'toggle'),
              child: Text(
                c.suspended ? 'Reactivate company' : 'Suspend company',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plan an admin picked and for how long. An empty [planId] means no plan.
/// A null [months] keeps the plan's own length.
class PlanChoice {
  const PlanChoice(this.planId, this.months);

  final String planId;
  final int? months;
}

/// Picks a plan for a company and how long it runs, or takes the plan away.
class CompanyPlanSheet extends StatefulWidget {
  const CompanyPlanSheet({
    super.key,
    required this.company,
    required this.plans,
  });

  final AdminCompany company;
  final List<AdminPlanOption> plans;

  @override
  State<CompanyPlanSheet> createState() => _CompanyPlanSheetState();
}

class _CompanyPlanSheetState extends State<CompanyPlanSheet> {
  static const _durations = [1, 3, 6, 12];

  /// Null: the plan's own length (a yearly plan stays yearly).
  int? _months;

  @override
  Widget build(BuildContext context) {
    final c = widget.company;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminSheetHeader('Plan for ${c.name}'),
            Text(
              'How long should the plan run?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text("Plan's own"),
                  selected: _months == null,
                  onSelected: (_) => setState(() => _months = null),
                ),
                for (final m in _durations)
                  ChoiceChip(
                    label: Text(m == 1 ? '1 month' : '$m months'),
                    selected: _months == m,
                    onSelected: (_) => setState(() => _months = m),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (widget.plans.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No active plans. Create one first.'),
              ),
            for (final p in widget.plans)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                trailing: p.id == c.planId
                    ? const Icon(Icons.check_circle_rounded, color: good)
                    : null,
                onTap: () => Navigator.pop(context, PlanChoice(p.id, _months)),
              ),
            if (c.planId != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'No plan (remove the plan)',
                  style: TextStyle(color: bad),
                ),
                onTap: () => Navigator.pop(context, const PlanChoice('', null)),
              ),
          ],
        ),
      ),
    );
  }
}

/// What an admin chose for a company's location limit. A null [value] means
/// "use the plan's limit"; otherwise a whole number or 'unlimited'.
class LocationLimitChoice {
  const LocationLimitChoice(this.value);

  final Object? value;
}

/// Sets a company's own GBP location limit, which replaces the plan's.
class LocationLimitSheet extends StatefulWidget {
  const LocationLimitSheet({super.key, required this.company});

  final AdminCompany company;

  @override
  State<LocationLimitSheet> createState() => _LocationLimitSheetState();
}

enum _LimitMode { plan, unlimited, number }

class _LocationLimitSheetState extends State<LocationLimitSheet> {
  final _number = TextEditingController();
  late _LimitMode _mode;
  String? _error;

  @override
  void initState() {
    super.initState();
    final o = widget.company.locationLimitOverride;
    if (o == null) {
      _mode = _LimitMode.plan;
    } else if (o < 0) {
      _mode = _LimitMode.unlimited;
    } else {
      _mode = _LimitMode.number;
      _number.text = '$o';
    }
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _save() {
    switch (_mode) {
      case _LimitMode.plan:
        Navigator.pop(context, const LocationLimitChoice(null));
      case _LimitMode.unlimited:
        Navigator.pop(context, const LocationLimitChoice('unlimited'));
      case _LimitMode.number:
        final n = int.tryParse(_number.text.trim());
        if (n == null || n < 0 || n > 100000) {
          setState(() => _error = 'Enter a whole number from 0 to 100000.');
          return;
        }
        Navigator.pop(context, LocationLimitChoice(n));
    }
  }

  Widget _option(_LimitMode m, String title, String subtitle) {
    final on = _mode == m;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        on
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        color: on ? royalIndigo : muted,
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: () => setState(() {
        _mode = m;
        _error = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.company;
    final o = c.locationLimitOverride;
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
            AdminSheetHeader('Location limit for ${c.name}'),
            Text(
              o == null
                  ? 'Right now: ${c.locationLimitLabel}, from the plan.'
                  : 'Right now: ${c.locationLimitLabel}, set by you.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: muted),
            ),
            const SizedBox(height: 6),
            _option(
              _LimitMode.plan,
              "Use the plan's limit",
              'No limit of your own for this company.',
            ),
            _option(
              _LimitMode.unlimited,
              'Unlimited',
              'They can connect as many locations as they like.',
            ),
            _option(
              _LimitMode.number,
              'A number',
              'Replaces the plan for this company.',
            ),
            if (_mode == _LimitMode.number)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextField(
                  controller: _number,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: adminInput(
                    'How many locations',
                  ).copyWith(errorText: _error),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
              ),
            const SizedBox(height: 14),
            FilledButton(onPressed: _save, child: const Text('Save limit')),
          ],
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text, this.color);

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CompanyForm extends StatefulWidget {
  const _CompanyForm({required this.company, required this.plans});

  final AdminCompany? company;
  final List<AdminPlanOption> plans;

  @override
  State<_CompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends State<_CompanyForm> {
  late final _company = TextEditingController(text: widget.company?.name ?? '');
  late final _owner = TextEditingController(
    text: widget.company?.ownerName ?? '',
  );
  late final _email = TextEditingController(
    text: widget.company?.ownerEmail ?? '',
  );
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String? _planId;
  bool _busy = false;

  bool get _editing => widget.company != null;

  @override
  void dispose() {
    _company.dispose();
    _owner.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  void _message(String text) {
    NoticeScope.show(context, text);
  }

  Future<void> _save() async {
    if (_company.text.trim().isEmpty ||
        _owner.text.trim().isEmpty ||
        _email.text.trim().isEmpty) {
      _message('Company, owner name and email are required.');
      return;
    }
    if (!_editing && _password.text.length < 8) {
      _message('Password must be at least 8 characters.');
      return;
    }
    if (_editing && _password.text.isNotEmpty && _password.text.length < 8) {
      _message('The new password must be at least 8 characters.');
      return;
    }
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{
        'company_name': _company.text.trim(),
        'owner_name': _owner.text.trim(),
        'owner_email': _email.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_password.text.isNotEmpty) 'password': _password.text,
        if (!_editing && _planId != null) 'plan_id': _planId,
      };
      if (_editing) {
        await AdminService.updateCompany(widget.company!.id, body);
      } else {
        await AdminService.createCompany(body);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _message(friendlyException(e).message);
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
            AdminSheetHeader(_editing ? 'Edit company' : 'New company'),
            TextField(
              controller: _company,
              decoration: adminInput('Company name'),
            ),
            const SizedBox(height: 12),
            TextField(controller: _owner, decoration: adminInput('Owner name')),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: adminInput('Owner email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: adminInput('Phone (optional)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: adminInput(
                _editing
                    ? 'New password (leave empty to keep)'
                    : 'Password (min 8)',
              ),
            ),
            if (!_editing && widget.plans.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _planId,
                isExpanded: true,
                decoration: adminInput('Plan (optional)'),
                items: [
                  for (final p in widget.plans)
                    DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (v) => setState(() => _planId = v),
              ),
            ],
            const SizedBox(height: 18),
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
                  : Text(_editing ? 'Save changes' : 'Create company'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditsSheet extends StatefulWidget {
  const _CreditsSheet({required this.name});

  final String name;

  @override
  State<_CreditsSheet> createState() => _CreditsSheetState();
}

class _CreditsSheetState extends State<_CreditsSheet> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final n = int.tryParse(_amount.text.trim());
    if (n == null || n < 1 || n > 1000000) {
      NoticeScope.show(context, 'Enter a number between 1 and 1,000,000.');
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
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
            AdminSheetHeader('Add credits to ${widget.name}'),
            Wrap(
              spacing: 8,
              children: [
                for (final n in [50, 100, 500, 1000])
                  ActionChip(
                    label: Text('$n'),
                    onPressed: () => setState(() => _amount.text = '$n'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: adminInput('Credits to add'),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _submit, child: const Text('Add credits')),
          ],
        ),
      ),
    );
  }
}

class _UsersSheet extends StatefulWidget {
  const _UsersSheet({required this.company});

  final AdminCompany company;

  @override
  State<_UsersSheet> createState() => _UsersSheetState();
}

class _UsersSheetState extends State<_UsersSheet> {
  List<AdminUser> _users = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final u = await AdminService.companyUsers(widget.company.id);
      if (!mounted) return;
      setState(() {
        _users = u;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset(AdminUser u) async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New password for ${u.name}'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'New password (min 8)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || !mounted) return;
    if (password.length < 8) {
      NoticeScope.show(context, 'Password must be at least 8 characters.');
      return;
    }
    try {
      final msg = await AdminService.resetUserPassword(
        widget.company.id,
        u.id,
        password,
      );
      if (mounted) {
        NoticeScope.show(context, msg.isEmpty ? 'Password updated' : msg);
      }
    } catch (e) {
      if (mounted) {
        NoticeScope.show(context, friendlyException(e).message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminSheetHeader('Users of ${widget.company.name}'),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                AdminMessage(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load users',
                  text: _error!,
                  onRetry: _load,
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final u in _users)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            u.name,
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text('${u.email}  ·  ${u.role}'),
                          trailing: TextButton(
                            onPressed: () => _reset(u),
                            child: const Text('Reset password'),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
